import Foundation

/// Messages between the bridge and the app (protocol/README.md). Reference:
/// bridge/src/protocol.rs. The bridge, not the app, writes hook output, so
/// the app only reads requests and events and writes decisions.
public enum YaapProtocol {
    /// Protocol version carried in every bridge → app message.
    public static let version: UInt64 = 1

    /// What Claude is told when you deny in Yaap without a reason. The bridge
    /// adds it; the app only shows it.
    public static let defaultDenyMessage = "Denied in Yaap."

    /// Reads one line from the bridge. `nil` means drop the connection without
    /// a reply (garbage, an unknown message type, or a request of an unknown
    /// kind), as the reference dev app does.
    public static func parse(line: String) -> Message? {
        parse(bytes: Array(line.utf8))
    }

    /// Like `parse(line:)`, straight from the socket's bytes.
    public static func parse(bytes: [UInt8]) -> Message? {
        guard let message = try? JSON.parse(bytes) else { return nil }
        switch message["type"].string {
        case "event":
            return .event(Event(sentAt: message["sentAt"].uint64 ?? 0, hook: message["hook"], host: message["host"]))
        case "request":
            let id = message["id"].string ?? ""
            guard let kind = message["kind"].string.flatMap(RequestKind.init(rawValue:)) else { return nil }
            if message["v"] != JSON(version) {
                return .unsupported(id: id, version: message["v"])
            }
            return .request(Request(
                id: id,
                kind: kind,
                sentAt: message["sentAt"].uint64 ?? 0,
                hook: message["hook"],
                host: message["host"],
                sessionTitle: message["sessionTitle"].string.flatMap { $0.isEmpty ? nil : $0 }
            ))
        default:
            return nil
        }
    }

    /// Tools the Claude desktop app runs for itself (`mcp__ccd_*`, such as
    /// `mcp__ccd_turn__wrap_up`). They have their own UI in the Desktop app, so
    /// Yaap passes their requests to Claude and leaves them out of the session
    /// list. Reference: `is_host_internal_tool` in bridge/src/protocol.rs.
    public static func isHostInternalTool(_ hook: JSON) -> Bool {
        hook["tool_name"].string?.hasPrefix("mcp__ccd_") ?? false
    }

    /// Whether this hook payload is a question Yaap can answer.
    public static func isQuestion(_ hook: JSON) -> Bool {
        hook["tool_name"] == "AskUserQuestion" && !(hook["tool_input"]["questions"].array ?? []).isEmpty
    }
}

public enum RequestKind: String, Sendable {
    /// From `PermissionRequest`.
    case permission
    /// `AskUserQuestion`, from its `PermissionRequest`, which Claude sends
    /// while its own question screen shows (protocol rule 6).
    case question
}

/// A message from the bridge.
public enum Message: Sendable, Equatable {
    case request(Request)
    case event(Event)
    /// A request in a protocol version this app doesn't speak: reply `pass`
    /// so Claude Code asks as usual.
    case unsupported(id: String, version: JSON)
}

/// A request the app shows as a card. `hook` is the hook payload, unchanged.
public struct Request: Sendable, Equatable {
    public let id: String
    public let kind: RequestKind
    public let sentAt: UInt64
    public let hook: JSON
    public let host: JSON
    /// The session's title from its transcript, read by the bridge
    /// (bridge/src/session.rs), or nil if it has none yet.
    public let sessionTitle: String?

    public init(id: String, kind: RequestKind, sentAt: UInt64, hook: JSON, host: JSON, sessionTitle: String? = nil) {
        self.id = id
        self.kind = kind
        self.sentAt = sentAt
        self.hook = hook
        self.host = host
        self.sessionTitle = sessionTitle
    }

    public var sessionID: String? { hook["session_id"].string }
    public var toolName: String? { hook["tool_name"].string }
    /// A friendly name for the app the session runs in, e.g. "iTerm".
    public var appName: String? { host["app"].string }
    /// The `claude` process, if the bridge saw `CLAUDE_PID`.
    public var claudePID: Int32? { host["claudePid"].uint64.flatMap { Int32(exactly: $0) } }
    /// The last part of the session's working folder, e.g. "demo".
    public var project: String? { Self.project(cwd: hook["cwd"].string) }

    static func project(cwd: String?) -> String? {
        cwd?.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init)
    }
}

/// A session event (`PostToolUse`, `Stop`, …), with private fields already
/// stripped by the bridge.
public struct Event: Sendable, Equatable {
    public let sentAt: UInt64
    public let hook: JSON
    public let host: JSON

    public init(sentAt: UInt64, hook: JSON, host: JSON) {
        self.sentAt = sentAt
        self.hook = hook
        self.host = host
    }

    public var sessionID: String? { hook["session_id"].string }
    public var name: String? { hook["hook_event_name"].string }
}

/// The app's answer to a request.
public enum Decision: Sendable, Equatable {
    /// `updatedPermissions` holds "always allow" options exactly as Claude
    /// sent them in `permission_suggestions`.
    case allow(updatedPermissions: [JSON] = [])
    case deny(message: String? = nil)
    /// Answers keyed by question text.
    case answer(JSON.Object)
    /// Let Claude Code show its own prompt.
    case pass

    public var action: String {
        switch self {
        case .allow: return "allow"
        case .deny: return "deny"
        case .answer: return "answer"
        case .pass: return "pass"
        }
    }

    /// The app → bridge message (`decision_message` in Rust).
    public func message(id: String) -> JSON {
        var object: JSON.Object = ["type": "decision", "id": .string(id), "action": .string(action)]
        switch self {
        case .allow(let rules) where !rules.isEmpty: object["updatedPermissions"] = .array(rules)
        case .deny(let message?): object["message"] = .string(message)
        case .answer(let answers): object["answers"] = .object(answers)
        default: break
        }
        return .object(object)
    }

    /// The line to write to the bridge, newline included.
    public func line(id: String) -> String { message(id: id).serialized() + "\n" }

    /// Reads a decision as the bridge does (`parse_decision` in Rust): anything
    /// malformed, or meant for another request, is `pass`.
    public static func parse(line: String, id: String) -> Decision {
        guard let message = try? JSON.parse(line.trimmingCharacters(in: .whitespacesAndNewlines)),
              message["type"] == "decision", message["id"] == .string(id)
        else { return .pass }
        switch message["action"].string {
        case "allow": return .allow(updatedPermissions: message["updatedPermissions"].array ?? [])
        case "deny": return .deny(message: message["message"].string)
        case "answer":
            guard let answers = message["answers"].object else { return .pass }
            return .answer(answers)
        default: return .pass
        }
    }
}

extension JSON.Object: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, JSON)...) { self.init(elements) }
}
