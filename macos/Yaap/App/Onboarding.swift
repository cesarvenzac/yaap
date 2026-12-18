import Darwin
import Foundation
import os
import ServiceManagement
import YaapCore

/// What the welcome window needs: finding the `claude` command, running the
/// plugin commands when you click "Run them for me", a test request through
/// the real bridge, and launch at login. Nothing here runs by itself except
/// the read-only checks (`claude --version`, `claude plugin list --json`).
enum Onboarding {
    /// The two commands that install the plugin, in order.
    static let pluginCommands: [[String]] = [
        ["claude", "plugin", "marketplace", "add", "cesarvenzac/yaap"],
        ["claude", "plugin", "install", "yaap@yaap", "--scope", "user"],
    ]

    static func display(_ command: [String]) -> String { command.joined(separator: " ") }

    /// Both commands as one line for a terminal.
    static var pluginCommandLine: String { pluginCommands.map(display).joined(separator: " && ") }

    static let log = Logger(subsystem: "io.github.cesarvenzac.Yaap", category: "onboarding")
}

// MARK: - Finding claude

/// The `claude` command as your terminal sees it. Apps opened from the Finder
/// don't get your shell's PATH, so it comes from a login shell.
struct ClaudeCLI: Equatable, Sendable {
    /// The executable, e.g. `~/.local/bin/claude`.
    let path: String
    /// It is on your shell's PATH, so the commands work typed in a terminal.
    let onPath: Bool
    /// Your shell's PATH, with the executable's folder added: `claude` may be
    /// a Node script that needs `node` beside it.
    let searchPath: String

    /// Places installers put `claude` when it isn't on PATH.
    static func usualPlaces(home: String) -> [String] {
        [home + "/.local/bin/claude", home + "/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
    }

    /// Looks through `searchPath` (your login shell's PATH), then the usual
    /// places.
    static func find(searchPath: String?, home: String = YaapPaths.home,
                     isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> ClaudeCLI?
    {
        let folders = (searchPath ?? "").split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        let base = searchPath.flatMap { $0.isEmpty ? nil : $0 } ?? "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        for folder in folders {
            let candidate = (folder as NSString).appendingPathComponent("claude")
            if isExecutable(candidate) {
                return ClaudeCLI(path: candidate, onPath: true, searchPath: base)
            }
        }
        for candidate in usualPlaces(home: home) where isExecutable(candidate) {
            let folder = (candidate as NSString).deletingLastPathComponent
            return ClaudeCLI(path: candidate, onPath: false, searchPath: folder + ":" + base)
        }
        return nil
    }

    /// `~/…` for paths in your home folder.
    var displayPath: String { Self.abbreviate(path) }

    static func abbreviate(_ path: String, home: String = YaapPaths.home) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// Your login shell's PATH: an interactive login shell, as a terminal
    /// starts it, so `.zshrc` and `.bash_profile` count. Nil if it fails or
    /// takes more than a few seconds.
    static func loginShellPath() async -> String? {
        let marker = "__YAAP_PATH__"
        let script = "printf '\(marker)%s\(marker)' \"$PATH\""
        // A shell set up to start tmux or another shell may never run the
        // command interactively; a plain login shell is the fallback.
        for flags in [["-l", "-i"], ["-l"]] {
            let result = await CommandRun.run(
                executable: loginShell(), arguments: flags + ["-c", script],
                environment: CommandRun.baseEnvironment(path: "/usr/bin:/bin:/usr/sbin:/sbin"), timeout: 8)
            if let path = pathBetweenMarkers(result.output, marker: marker) { return path }
        }
        return nil
    }

    /// The PATH a shell printed between two markers; shells may print other
    /// things (a greeting, warnings) around it.
    static func pathBetweenMarkers(_ output: String, marker: String = "__YAAP_PATH__") -> String? {
        let parts = output.components(separatedBy: marker)
        guard parts.count >= 3 else { return nil }
        let path = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    /// Your login shell from the user database (GUI apps may not have $SHELL).
    static func loginShell() -> String {
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let path = String(cString: shell)
            if path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return "/bin/zsh"
    }

    /// The environment the plugin commands run in: yours, as far as Yaap can
    /// tell, without anything from Yaap's own launch.
    var environment: [String: String] {
        var env = CommandRun.baseEnvironment(path: searchPath)
        // A private repository must fail, not wait for a password nobody sees.
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["NO_COLOR"] = "1"
        return env
    }

    /// `claude --version`'s first line, e.g. "2.1.332 (Claude Code)".
    func version() async -> String? {
        let result = await CommandRun.run(executable: path, arguments: ["--version"], environment: environment, timeout: 15)
        guard result.status == 0 else { return nil }
        let line = result.output.split(separator: "\n").first.map { $0.trimmingCharacters(in: .whitespaces) }
        return line?.isEmpty == false ? line : nil
    }

    /// Whether `yaap@yaap` is installed, from `claude plugin list --json`.
    func pluginStatus() async -> PluginStatus {
        let result = await CommandRun.run(executable: path, arguments: ["plugin", "list", "--json"],
                                          environment: environment, timeout: 20, mergeErrors: false)
        guard result.status == 0 else { return .unknown }
        return PluginStatus(listJSON: result.output)
    }
}

enum PluginStatus: Equatable, Sendable {
    case installed
    /// Installed but turned off (`claude plugin enable yaap@yaap`).
    case disabled
    case notInstalled
    /// `claude plugin list` failed or printed something else.
    case unknown

    init(listJSON: String) {
        guard let list = (try? JSON.parse(listJSON))?.array else {
            self = .unknown
            return
        }
        guard let entry = list.first(where: { $0["id"].string == "yaap@yaap" }) else {
            self = .notInstalled
            return
        }
        self = entry["enabled"].bool == false ? .disabled : .installed
    }
}

// MARK: - Running a command

/// Runs a command and collects its output, optionally line by line as it
/// comes. Never reads stdin (it gets /dev/null), so it can't wait for input.
enum CommandRun {
    struct Result: Equatable, Sendable {
        /// The exit status; -1 if it couldn't start, -2 if it timed out.
        var status: Int32
        var output: String

        static let didNotStart: Int32 = -1
        static let timedOut: Int32 = -2
    }

    /// The little an app passes on to commands it runs for you.
    static func baseEnvironment(path: String) -> [String: String] {
        let mine = ProcessInfo.processInfo.environment
        var env: [String: String] = ["PATH": path, "HOME": YaapPaths.home, "TERM": "dumb"]
        for key in ["USER", "LOGNAME", "TMPDIR", "LANG", "LC_ALL", "SHELL", "SSH_AUTH_SOCK"] {
            if let value = mine[key], !value.isEmpty { env[key] = value }
        }
        if env["USER"] == nil { env["USER"] = NSUserName() }
        if env["SHELL"] == nil { env["SHELL"] = ClaudeCLI.loginShell() }
        return env
    }

    /// Runs `executable` with `arguments`. `onOutput` gets each piece of
    /// output on the main queue, in order.
    static func run(executable: String, arguments: [String], environment: [String: String],
                    timeout: TimeInterval, mergeErrors: Bool = true,
                    onOutput: (@MainActor @Sendable (String) -> Void)? = nil) async -> Result
    {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = environment
            process.currentDirectoryURL = URL(fileURLWithPath: YaapPaths.home)
            process.standardInput = FileHandle.nullDevice
            let out = Pipe()
            process.standardOutput = out
            process.standardError = mergeErrors ? out : FileHandle.nullDevice

            let collected = Collected(reader: out.fileHandleForReading)
            out.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    handle.readabilityHandler = nil
                    collected.finishReading()
                    return
                }
                collected.append(data)
                if let onOutput {
                    let text = String(decoding: data, as: UTF8.self)
                    DispatchQueue.main.async { MainActor.assumeIsolated { onOutput(text) } }
                }
            }
            collected.onDone = { status, data in
                continuation.resume(returning: Result(status: status, output: String(decoding: data, as: UTF8.self)))
            }
            process.terminationHandler = { process in
                collected.exited(process.terminationReason == .exit ? process.terminationStatus : 128 + process.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                out.fileHandleForReading.readabilityHandler = nil
                Onboarding.log.error("Couldn't start \(executable, privacy: .public): \(error.localizedDescription, privacy: .public)")
                collected.failed(Result.didNotStart, message: error.localizedDescription)
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                guard process.isRunning else { return }
                collected.markTimedOut()
                process.terminate()
            }
        }
    }

    /// Output and exit, from two threads; done once both are in.
    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private let reader: FileHandle
        private var data = Data()
        private var status: Int32?
        private var readingDone = false
        private var timedOut = false
        private var finished = false
        var onDone: ((Int32, Data) -> Void)?

        init(reader: FileHandle) {
            self.reader = reader
        }

        func append(_ more: Data) { lock.withLock { if !finished { data.append(more) } } }
        func markTimedOut() { lock.withLock { timedOut = true } }

        func finishReading() {
            lock.lock()
            readingDone = true
            finishIfReady()
        }

        func exited(_ code: Int32) {
            lock.lock()
            status = code
            finishIfReady()
            // Something it started in the background may hold the output
            // open; don't wait for that.
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { [self] in
                lock.lock()
                if !readingDone {
                    reader.readabilityHandler = nil
                    readingDone = true
                }
                finishIfReady()
            }
        }

        func failed(_ code: Int32, message: String) {
            lock.lock()
            data = Data(message.utf8)
            status = code
            readingDone = true
            finishIfReady()
        }

        /// Called with the lock held; releases it.
        private func finishIfReady() {
            guard let status, readingDone, !finished, let onDone else {
                lock.unlock()
                return
            }
            finished = true
            let result = (timedOut ? Result.timedOut : status, data)
            lock.unlock()
            onDone(result.0, result.1)
        }
    }

    /// Terminal colour codes and carriage-return progress lines, removed.
    static func plainText(_ text: String) -> String {
        let noEscapes = text.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
        return noEscapes.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.split(separator: "\r").last.map(String.init) ?? "" }
            .joined(separator: "\n")
    }
}

// MARK: - The test request

/// A sample permission request through the real bridge, the way Claude
/// Code's hook sends one. The bridge prints what Claude Code would get back;
/// Yaap reads it here, so nothing reaches Claude.
enum TestRequest {
    enum Outcome: Equatable, Sendable {
        case allowed
        case denied
        /// "Answer in Claude", or the card went away: Claude Code would
        /// show its own prompt.
        case passed
        case failed(String)
    }

    static let command = "echo \"Hello from Yaap\""

    static func hook(home: String = YaapPaths.home) -> JSON {
        [
            "session_id": "yaap-test-request",
            "cwd": .string(home + "/Test request"),
            "permission_mode": "default",
            "hook_event_name": "PermissionRequest",
            "tool_name": "Bash",
            "tool_input": [
                "command": .string(command),
                "description": "A test from Yaap's welcome window. Nothing runs and nothing reaches Claude.",
            ],
        ]
    }

    /// The bridge's environment: just enough for the card to say it comes
    /// from Yaap, and none of Yaap's own (a `CLAUDE_PID` would tie the card
    /// to a session).
    static func environment(socket: String = YaapPaths.socket) -> [String: String] {
        ["HOME": YaapPaths.home, "PATH": "/usr/bin:/bin", "YAAP_SOCKET": socket, "TERM_PROGRAM": "Yaap"]
    }

    /// Sends the request and waits until you decide in the panel.
    static func send(bridge: String = YaapPaths.bundledBridge, socket: String = YaapPaths.socket) async -> Outcome {
        guard FileManager.default.isExecutableFile(atPath: bridge) else {
            return .failed("This build of Yaap has no bridge inside.")
        }
        let input = hook().serialized()
        let result = await CommandRun.runWithInput(
            executable: bridge, arguments: ["permission"], input: input,
            environment: environment(socket: socket))
        guard result.status == 0 else { return .failed("The bridge stopped (status \(result.status)).") }
        return outcome(bridgeOutput: result.output)
    }

    /// What Claude Code would have been told, from the bridge's output.
    static func outcome(bridgeOutput: String) -> Outcome {
        let text = bridgeOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .passed }
        guard let json = try? JSON.parse(text) else { return .failed("The bridge printed something unexpected.") }
        switch json["hookSpecificOutput"]["decision"]["behavior"].string {
        case "allow": return .allowed
        case "deny": return .denied
        default: return .failed("The bridge printed something unexpected.")
        }
    }
}

extension CommandRun {
    /// Runs a command with `input` on stdin and waits as long as it takes
    /// (the bridge waits for your click). Stdout only.
    static func runWithInput(executable: String, arguments: [String], input: String,
                             environment: [String: String]) async -> Result
    {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = environment
                let stdin = Pipe(), stdout = Pipe()
                process.standardInput = stdin
                process.standardOutput = stdout
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: Result(status: Result.didNotStart, output: error.localizedDescription))
                    return
                }
                // The throwing write: the old one raises if the bridge has gone.
                try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
                try? stdin.fileHandleForWriting.close()
                let data = stdout.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: Result(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self)))
            }
        }
    }
}

// MARK: - Launch at login

/// Launch at login, through `SMAppService.mainApp`. Off until you turn it on.
@MainActor
@Observable
final class LoginItem {
    enum State: Equatable {
        case off
        case on
        /// Registered, but macOS wants you to allow it in System Settings ›
        /// General › Login Items.
        case needsApproval
    }

    private(set) var state: State = .off
    /// The last error from turning it on or off, for the window and menu.
    private(set) var error: String?

    private let service: LoginService

    init(service: LoginService = SystemLoginService()) {
        self.service = service
        refresh()
    }

    var isOn: Bool { state != .off }

    /// Reads the state again: you can change it in System Settings too.
    func refresh() {
        switch service.status {
        case .enabled: state = .on
        case .requiresApproval: state = .needsApproval
        default: state = .off
        }
    }

    func set(_ on: Bool) {
        error = nil
        do {
            if on { try service.register() } else { try service.unregister() }
        } catch {
            self.error = error.localizedDescription
            Onboarding.log.error("Launch at login \(on ? "on" : "off", privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
    }

    func openSystemSettings() {
        service.openSettings()
    }
}

/// `SMAppService.mainApp`, or a stand-in for tests.
@MainActor
protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    func openSettings()
}

struct SystemLoginService: LoginService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
