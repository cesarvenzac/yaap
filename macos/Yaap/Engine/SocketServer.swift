import Darwin
import Foundation
import os
import YaapCore

/// What the socket server tells its owner, in the order it happened.
enum ServerEvent: Sendable {
    /// A message from the bridge. For requests (and unsupported requests) the
    /// connection stays open until the owner closes it.
    case message(Message, Connection)
    /// A request's bridge went away before the owner closed its connection:
    /// the hook timed out, or Claude Code stopped.
    case closed(Connection)
}

/// Listens on the Unix socket the bridge connects to (protocol/README.md):
/// a folder only you can open, a socket only you can open, and every peer's
/// user ID checked. One JSON object per line, one connection per message.
///
/// All socket work happens on one serial queue. `deliver` is called on that
/// queue, in order.
final class SocketServer: @unchecked Sendable {
    enum StartError: Error, Equatable, LocalizedError {
        case alreadyRunning
        case pathTooLong
        case system(String, Int32)

        var errorDescription: String? {
            switch self {
            case .alreadyRunning: return "Another Yaap is already running."
            case .pathTooLong: return "The socket path is too long."
            case .system(let call, let code): return "\(call) failed: \(String(cString: strerror(code)))"
            }
        }
    }

    /// The longest line accepted. Hook payloads carry the tool input, and a
    /// `Write` can hold a whole file.
    static let maxLineBytes = 64 << 20

    let path: String
    private let deliver: @Sendable (ServerEvent) -> Void
    private let queue = DispatchQueue(label: "io.github.cesarvenzac.Yaap.socket")
    private var acceptSource: DispatchSourceRead?
    private var connections: [UUID: Connection] = [:]
    private static let log = Logger(subsystem: "io.github.cesarvenzac.Yaap", category: "socket")

    init(path: String, deliver: @escaping @Sendable (ServerEvent) -> Void) {
        self.path = path
        self.deliver = deliver
    }

    /// Binds the socket, replacing a stale one. Throws `.alreadyRunning` if
    /// another app is listening there.
    func start() throws {
        let folder = (path as NSString).deletingLastPathComponent
        if !FileManager.default.fileExists(atPath: folder) {
            try FileManager.default.createDirectory(
                atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
        }

        if FileManager.default.fileExists(atPath: path) || (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil {
            if Self.someoneIsListening(at: path) { throw StartError.alreadyRunning }
            unlink(path)
        }

        var address = try Self.address(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw StartError.system("socket", errno) }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0 else {
            let code = errno
            Darwin.close(fd)
            throw StartError.system("bind", code)
        }
        guard chmod(path, 0o600) == 0, listen(fd, 64) == 0 else {
            let code = errno
            Darwin.close(fd)
            unlink(path)
            throw StartError.system("listen", code)
        }
        Self.configure(fd)

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptAll(fd) }
        source.setCancelHandler { Darwin.close(fd) }
        queue.sync { acceptSource = source }
        source.resume()
    }

    /// Stops listening and closes every connection; their bridges exit
    /// quietly and Claude Code asks as usual.
    func stop() {
        let wasListening = queue.sync {
            let listening = acceptSource != nil
            acceptSource?.cancel()
            acceptSource = nil
            for connection in Array(connections.values) { connection.closeOnQueue() }
            connections.removeAll()
            return listening
        }
        // Only our own socket: never another Yaap's.
        if wasListening { unlink(path) }
    }

    /// Whether an app is accepting connections on this path.
    static func someoneIsListening(at path: String) -> Bool {
        guard var address = try? address(path) else { return false }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        return connected == 0
    }

    // MARK: Queue only

    private func acceptAll(_ listener: Int32) {
        while true {
            let fd = accept(listener, nil, nil)
            if fd < 0 {
                if errno == EINTR { continue }
                return // EAGAIN: nothing more waiting
            }
            Self.configure(fd)
            guard Self.peerIsMe(fd) else {
                Self.log.error("Dropped a connection from another user")
                Darwin.close(fd)
                continue
            }
            let connection = Connection(fd: fd, queue: queue)
            connections[connection.id] = connection
            connection.start(
                onMessage: { [weak self] message, connection in
                    guard let self else { return }
                    switch message {
                    case nil:
                        // Garbage: drop it without a reply.
                        self.forget(connection)
                    case .event(let event)?:
                        // Events never wait for a reply.
                        self.forget(connection)
                        self.deliver(.message(.event(event), connection))
                    case let message?:
                        self.deliver(.message(message, connection))
                    }
                },
                onClosed: { [weak self] connection, byPeer in
                    guard let self else { return }
                    self.connections[connection.id] = nil
                    if byPeer { self.deliver(.closed(connection)) }
                }
            )
        }
    }

    private func forget(_ connection: Connection) {
        connections[connection.id] = nil
        connection.closeOnQueue()
    }

    private static func configure(_ fd: Int32) {
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var one: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
    }

    private static func peerIsMe(_ fd: Int32) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == getuid()
    }

    private static func address(_ path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard !bytes.isEmpty, bytes.count < capacity else { throw StartError.pathTooLong }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        return address
    }
}

/// One bridge connection. Reads its one message, then (for requests) waits
/// for the bridge to go away or for the app to answer.
final class Connection: @unchecked Sendable, Hashable {
    let id = UUID()
    private let fd: Int32
    private let queue: DispatchQueue
    // Queue only:
    private var source: DispatchSourceRead?
    private var buffer: [UInt8] = []
    private var gotMessage = false
    private var closed = false
    private var onMessage: ((Message?, Connection) -> Void)?
    private var onClosed: ((Connection, Bool) -> Void)?

    fileprivate init(fd: Int32, queue: DispatchQueue) {
        self.fd = fd
        self.queue = queue
    }

    static func == (a: Connection, b: Connection) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Writes one line to the bridge. Safe from any thread.
    func send(_ line: String) {
        let bytes = Array(line.utf8)
        queue.async { [self] in
            guard !closed else { return }
            if !writeAll(bytes) { closeOnQueue() }
        }
    }

    /// Closes the connection; a waiting bridge then exits without output.
    /// Safe from any thread.
    func close() {
        queue.async { [self] in closeOnQueue() }
    }

    fileprivate func start(onMessage: @escaping (Message?, Connection) -> Void, onClosed: @escaping (Connection, Bool) -> Void) {
        self.onMessage = onMessage
        self.onClosed = onClosed
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.readAvailable() }
        source.setCancelHandler { [fd] in Darwin.close(fd) }
        self.source = source
        source.resume()
    }

    fileprivate func closeOnQueue() {
        finish(byPeer: false)
    }

    private func finish(byPeer: Bool) {
        guard !closed else { return }
        closed = true
        source?.cancel()
        source = nil
        let onClosed = self.onClosed
        self.onMessage = nil
        self.onClosed = nil
        onClosed?(self, byPeer)
    }

    private func readAvailable() {
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while !closed {
            let count = chunk.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if count > 0 {
                if !gotMessage { take(chunk[0..<count]) }
                continue
            }
            if count < 0, errno == EINTR { continue }
            if count < 0, errno == EAGAIN || errno == EWOULDBLOCK { return }
            // End of stream (or an error): a last line without a newline still counts.
            if !gotMessage, !buffer.isEmpty { deliver(buffer) }
            finish(byPeer: true)
            return
        }
    }

    private func take(_ bytes: ArraySlice<UInt8>) {
        if let newline = bytes.firstIndex(of: 0x0A) {
            buffer.append(contentsOf: bytes[bytes.startIndex..<newline])
            deliver(buffer)
        } else {
            buffer.append(contentsOf: bytes)
            if buffer.count > SocketServer.maxLineBytes { closeOnQueue() }
        }
    }

    private func deliver(_ line: [UInt8]) {
        gotMessage = true
        buffer = []
        onMessage?(YaapProtocol.parse(bytes: line), self)
    }

    private func writeAll(_ bytes: [UInt8]) -> Bool {
        var offset = 0
        while offset < bytes.count {
            let written = bytes.withUnsafeBytes { Darwin.write(fd, $0.baseAddress! + offset, bytes.count - offset) }
            if written > 0 {
                offset += written
            } else if written < 0, errno == EINTR {
                continue
            } else if written < 0, errno == EAGAIN {
                var pending = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                if poll(&pending, 1, 1000) <= 0 { return false }
            } else {
                return false
            }
        }
        return true
    }
}
