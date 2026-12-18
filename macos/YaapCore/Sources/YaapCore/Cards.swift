import Foundation

/// Why a card was withdrawn because its request was dealt with in Claude.
///
/// Phase 0 showed that Claude Code does not cancel a hook when you answer in
/// Claude's own prompt: the hook keeps waiting. So the app watches the
/// session's later events and withdraws the card itself, answering the
/// waiting bridge with `pass`. Reference: bridge/src/cards.rs; checked by
/// protocol/vectors/settles.json.
public enum Settled: String, Sendable, Equatable {
    /// The same tool call ran (or failed): it was allowed in Claude.
    case toolRan
    /// The turn ended, the session ended, or you typed a new prompt.
    case sessionMovedOn
    /// Claude has been idle for a minute: nothing can still be waiting.
    case sessionIdle
}

public enum Cards {
    /// Does this session event settle the pending request?
    ///
    /// `requestHook` / `requestSentAt` come from the `request` message,
    /// `eventHook` / `eventSentAt` from the `event` message. Events sent before
    /// the request (delivered late) never settle it.
    public static func settles(requestHook: JSON, requestSentAt: UInt64, eventHook: JSON, eventSentAt: UInt64) -> Settled? {
        guard let session = requestHook["session_id"].string,
              eventHook["session_id"].string == session,
              eventSentAt >= requestSentAt,
              let name = eventHook["hook_event_name"].string
        else { return nil }
        switch name {
        case "PostToolUse", "PostToolUseFailure":
            return sameCall(requestHook, eventHook) ? .toolRan : nil
        case "Stop", "StopFailure", "SessionEnd", "UserPromptSubmit":
            return .sessionMovedOn
        case "Notification":
            return eventHook["notification_type"] == "idle_prompt" ? .sessionIdle : nil
        default:
            // Not PreToolUse: with parallel tool calls, the next call can start
            // while this one still waits for you.
            return nil
        }
    }

    public static func settles(_ request: Request, by event: Event) -> Settled? {
        settles(requestHook: request.hook, requestSentAt: request.sentAt, eventHook: event.hook, eventSentAt: event.sentAt)
    }

    /// The same tool call: by `tool_use_id` when both sides have one,
    /// otherwise by tool and input (permission requests carry no
    /// `tool_use_id`, Phase 0). A question runs with its `answers` added to
    /// the input, so for `AskUserQuestion` only the questions are compared.
    /// Reference: `same_call` in bridge/src/cards.rs.
    static func sameCall(_ a: JSON, _ b: JSON) -> Bool {
        if let x = a["tool_use_id"].string, let y = b["tool_use_id"].string {
            return x == y
        }
        guard a["tool_name"] == b["tool_name"] else { return false }
        if a["tool_name"] == "AskUserQuestion" {
            let questions = a["tool_input"]["questions"]
            return !questions.isNull && questions == b["tool_input"]["questions"]
        }
        return a["tool_input"] == b["tool_input"]
    }
}
