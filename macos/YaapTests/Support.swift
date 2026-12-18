import Darwin
import Foundation
import Testing
import YaapCore

/// The bridge to test against: the one inside the built Yaap.app (the
/// scheme builds the app first), or `YAAP_TEST_BRIDGE`.
func bridgePath() -> String {
    if let path = ProcessInfo.processInfo.environment["YAAP_TEST_BRIDGE"], !path.isEmpty { return path }
    let products = Bundle(for: BundleToken.self).bundleURL.deletingLastPathComponent()
    return products.appendingPathComponent("Yaap.app/Contents/Helpers/yaap-bridge").path
}

private final class BundleToken {}

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // YaapTests
    .deletingLastPathComponent() // macos
    .deletingLastPathComponent()

func fixture(_ name: String) throws -> JSON {
    try JSON.parse(Data(contentsOf: repoRoot.appendingPathComponent("protocol/fixtures/\(name)")))
}

/// A fresh, short folder: Unix socket paths are limited to 104 bytes.
func temporaryFolder() -> String {
    let name = "yt-" + UUID().uuidString.prefix(8)
    var folder = NSTemporaryDirectory() + name
    if folder.utf8.count > 80 { folder = "/tmp/" + name }
    return folder
}

struct TimedOut: Error, CustomStringConvertible {
    let what: String
    var description: String { "timed out waiting for \(what)" }
}

@MainActor
func waitUntil(_ what: String, timeout: Duration = .seconds(10), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now > deadline { throw TimedOut(what: what) }
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// A SocketServer and CardStore, wired as the app wires them, on a socket of
/// their own.
@MainActor
final class Harness {
    let folder: String
    let socket: String
    let store: CardStore
    let server: SocketServer

    init(armDelay: TimeInterval = 0) throws {
        folder = temporaryFolder()
        socket = folder + "/y.sock"
        store = CardStore(armDelay: armDelay)
        let store = self.store
        server = SocketServer(path: socket) { event in
            DispatchQueue.main.async { MainActor.assumeIsolated { store.handle(event) } }
        }
        try server.start()
    }

    func stop() {
        server.stop()
        try? FileManager.default.removeItem(atPath: folder)
    }

    /// Runs `yaap-bridge <command>` with `hook` on stdin, as a hook would.
    func bridge(_ command: String, _ hook: JSON, env: [String: String] = [:]) throws -> BridgeRun {
        var environment = [
            "YAAP_SOCKET": socket,
            "CLAUDE_CODE_ENTRYPOINT": "claude-desktop",
            "HOME": NSHomeDirectory(),
            "PATH": "/usr/bin:/bin",
        ]
        environment.merge(env) { _, new in new }
        return try BridgeRun(arguments: [command], input: hook.serialized(), environment: environment)
    }

    func waitForCards(_ count: Int) async throws {
        try await waitUntil("\(count) card(s)") { store.cards.count == count }
    }
}

/// One run of the real bridge.
final class BridgeRun: @unchecked Sendable {
    struct Result {
        let stdout: String
        let stderr: String
        let status: Int32
        var json: JSON? { stdout.isEmpty ? nil : try? JSON.parse(stdout) }
    }

    private let process = Process()
    private let lock = NSLock()
    private var stdout = Data()
    private var stderr = Data()
    private var readsLeft = 2
    private var exited = false

    init(arguments: [String], input: String, environment: [String: String]) throws {
        let path = bridgePath()
        guard FileManager.default.isExecutableFile(atPath: path) else {
            throw BridgeMissing(path: path)
        }
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = environment
        let stdin = Pipe(), out = Pipe(), err = Pipe()
        process.standardInput = stdin
        process.standardOutput = out
        process.standardError = err
        process.terminationHandler = { [weak self] _ in self?.mark { $0.exited = true } }
        try process.run()
        for (pipe, isOut) in [(out, true), (err, false)] {
            DispatchQueue.global().async { [weak self] in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                self?.mark {
                    if isOut { $0.stdout = data } else { $0.stderr = data }
                    $0.readsLeft -= 1
                }
            }
        }
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
    }

    var pid: Int32 { process.processIdentifier }

    var isFinished: Bool { lock.withLock { exited && readsLeft == 0 } }

    func kill() {
        process.terminate()
    }

    @MainActor
    func result(timeout: Duration = .seconds(10)) async throws -> Result {
        try await waitUntil("the bridge to exit", timeout: timeout) { isFinished }
        return lock.withLock {
            Result(
                stdout: String(decoding: stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
                stderr: String(decoding: stderr, as: UTF8.self),
                status: process.terminationStatus
            )
        }
    }

    private func mark(_ change: (BridgeRun) -> Void) {
        lock.withLock { change(self) }
    }
}

struct BridgeMissing: Error, CustomStringConvertible {
    let path: String
    var description: String { "No yaap-bridge at \(path). Build the Yaap scheme first (it bundles the bridge), or set YAAP_TEST_BRIDGE." }
}

/// A hand-written client, for messages the real bridge never sends.
struct RawClient {
    let fd: Int32

    init(socket path: String) throws {
        fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { throw POSIXError(.ECONNREFUSED) }
    }

    func send(_ line: String) {
        let bytes = Array((line + "\n").utf8)
        _ = bytes.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
    }

    /// The next line, or nil when the app closes the connection first (or
    /// after `timeout` seconds).
    func readLine(timeout: Int32 = 5) -> String? {
        var data: [UInt8] = []
        var byte: UInt8 = 0
        while true {
            var pending = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&pending, 1, timeout * 1000) > 0 else { return nil }
            let count = Darwin.read(fd, &byte, 1)
            if count <= 0 { return data.isEmpty ? nil : String(decoding: data, as: UTF8.self) }
            if byte == 0x0A { return String(decoding: data, as: UTF8.self) }
            data.append(byte)
        }
    }

    func close() { Darwin.close(fd) }
}

/// A request message as the bridge builds it.
func requestLine(id: String, kind: String = "permission", hook: JSON, sentAt: UInt64, version: JSON = 1,
                 host: JSON = [:], sessionTitle: String? = nil) -> String {
    var fields: [(String, JSON)] = [("type", "request"), ("v", version), ("id", .string(id)), ("kind", .string(kind)),
                                    ("sentAt", JSON(sentAt)), ("hook", hook), ("host", host), ("bridge", "test")]
    if let sessionTitle { fields.append(("sessionTitle", .string(sessionTitle))) }
    return JSON.object(JSON.Object(fields)).serialized()
}

func eventLine(hook: JSON, sentAt: UInt64) -> String {
    let message: JSON = ["type": "event", "v": 1, "sentAt": JSON(sentAt), "hook": hook, "host": [:], "bridge": "test"]
    return message.serialized()
}

func nowMs() -> UInt64 { UInt64(Date().timeIntervalSince1970 * 1000) }
