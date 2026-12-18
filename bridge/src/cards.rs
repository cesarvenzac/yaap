//! When a card should go away because its request was dealt with in Claude.
//!
//! Phase 0 showed that Claude Code does not cancel a hook when you answer in
//! Claude's own prompt: the hook keeps waiting. So the app watches the
//! session's later events and withdraws the card itself, answering the
//! waiting bridge with `pass`.

use serde_json::Value;

/// Why a card was withdrawn, for the app's log and tests.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Settled {
    /// The same tool call ran (or failed): it was allowed in Claude.
    ToolRan,
    /// The turn ended, the session ended, or you typed a new prompt.
    SessionMovedOn,
    /// Claude has been idle for a minute: nothing can still be waiting.
    SessionIdle,
}

/// Does this session event settle the pending request?
///
/// `request_hook` / `request_sent_at` come from the `request` message,
/// `event_hook` / `event_sent_at` from the `event` message. Events sent before
/// the request (delivered late) never settle it.
pub fn settles(request_hook: &Value, request_sent_at: u64, event_hook: &Value, event_sent_at: u64) -> Option<Settled> {
    let session = request_hook["session_id"].as_str()?;
    if event_hook["session_id"].as_str() != Some(session) || event_sent_at < request_sent_at {
        return None;
    }
    match event_hook["hook_event_name"].as_str()? {
        "PostToolUse" | "PostToolUseFailure" if same_call(request_hook, event_hook) => Some(Settled::ToolRan),
        "Stop" | "StopFailure" | "SessionEnd" | "UserPromptSubmit" => Some(Settled::SessionMovedOn),
        "Notification" if event_hook["notification_type"] == "idle_prompt" => Some(Settled::SessionIdle),
        // Not PreToolUse: with parallel tool calls, the next call can start
        // while this one still waits for you.
        _ => None,
    }
}

/// The same tool call: by `tool_use_id` when both sides have one, otherwise
/// by tool and input (permission requests carry no `tool_use_id`, Phase 0).
/// A question runs with its `answers` added to the input, so for
/// `AskUserQuestion` only the questions are compared (Sprint 1).
fn same_call(a: &Value, b: &Value) -> bool {
    if let (Some(x), Some(y)) = (a["tool_use_id"].as_str(), b["tool_use_id"].as_str()) {
        return x == y;
    }
    if a["tool_name"] != b["tool_name"] {
        return false;
    }
    if a["tool_name"] == "AskUserQuestion" {
        let questions = &a["tool_input"]["questions"];
        return !questions.is_null() && *questions == b["tool_input"]["questions"];
    }
    a["tool_input"] == b["tool_input"]
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn request() -> Value {
        json!({"session_id": "s1", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
               "tool_input": {"command": "touch a.txt", "description": "Create a.txt"}})
    }

    fn event(name: &str) -> Value {
        json!({"session_id": "s1", "hook_event_name": name})
    }

    #[test]
    fn the_same_call_running_settles_it() {
        let mut ran = event("PostToolUse");
        ran["tool_name"] = json!("Bash");
        ran["tool_input"] = request()["tool_input"].clone();
        assert_eq!(settles(&request(), 10, &ran, 11), Some(Settled::ToolRan));
        ran["hook_event_name"] = json!("PostToolUseFailure");
        assert_eq!(settles(&request(), 10, &ran, 11), Some(Settled::ToolRan));
    }

    #[test]
    fn another_call_running_does_not() {
        let mut other = event("PostToolUse");
        other["tool_name"] = json!("Bash");
        other["tool_input"] = json!({"command": "ls"});
        assert_eq!(settles(&request(), 10, &other, 11), None);
        let mut next = event("PreToolUse");
        next["tool_name"] = json!("Read");
        assert_eq!(settles(&request(), 10, &next, 11), None);
    }

    #[test]
    fn the_session_moving_on_settles_it() {
        for name in ["Stop", "StopFailure", "SessionEnd", "UserPromptSubmit"] {
            assert_eq!(settles(&request(), 10, &event(name), 11), Some(Settled::SessionMovedOn), "{name}");
        }
    }

    #[test]
    fn idle_settles_it_but_waiting_for_permission_does_not() {
        let mut idle = event("Notification");
        idle["notification_type"] = json!("idle_prompt");
        assert_eq!(settles(&request(), 10, &idle, 11), Some(Settled::SessionIdle));
        let mut waiting = event("Notification");
        waiting["notification_type"] = json!("permission_prompt");
        assert_eq!(settles(&request(), 10, &waiting, 11), None);
    }

    #[test]
    fn other_sessions_and_older_events_never_do() {
        let mut elsewhere = event("Stop");
        elsewhere["session_id"] = json!("s2");
        assert_eq!(settles(&request(), 10, &elsewhere, 11), None);
        assert_eq!(settles(&request(), 10, &event("Stop"), 9), None);
        assert_eq!(settles(&json!({"hook_event_name": "PermissionRequest"}), 10, &event("Stop"), 11), None);
    }

    #[test]
    fn a_call_with_a_tool_use_id_is_matched_by_it() {
        // Should a request ever carry a tool_use_id, it decides.
        let question = json!({"session_id": "s1", "hook_event_name": "PermissionRequest", "tool_name": "AskUserQuestion",
                              "tool_use_id": "toolu_1", "tool_input": {"questions": [{"question": "Q?"}]}});
        // A PreToolUse event for it must not withdraw it.
        let mut own = question.clone();
        own["hook_event_name"] = json!("PreToolUse");
        assert_eq!(settles(&question, 10, &own, 10), None);
        // Answered in Claude: the tool runs with the answers added, so only
        // the tool_use_id still matches.
        let mut ran = event("PostToolUse");
        ran["tool_name"] = json!("AskUserQuestion");
        ran["tool_use_id"] = json!("toolu_1");
        ran["tool_input"] = json!({"questions": [{"question": "Q?"}], "answers": {"Q?": "A"}});
        assert_eq!(settles(&question, 10, &ran, 20), Some(Settled::ToolRan));
        ran["tool_use_id"] = json!("toolu_2");
        assert_eq!(settles(&question, 10, &ran, 20), None);
        assert_eq!(settles(&question, 10, &event("Stop"), 30), Some(Settled::SessionMovedOn));
    }

    #[test]
    fn a_question_from_permission_request_is_settled_by_its_questions() {
        // Recorded in the terminal: the request has no tool_use_id, and the
        // tool runs with the answers added.
        let fixture = |name: &str| -> Value {
            let path = format!("{}/../protocol/fixtures/{name}", env!("CARGO_MANIFEST_DIR"));
            serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
        };
        let asked = fixture("permission-request.ask-user-question.json");
        let ran = fixture("post-tool-use.ask-user-question.json");
        assert_eq!(settles(&asked, 10, &ran, 20), Some(Settled::ToolRan));
        let mut other = ran.clone();
        other["tool_input"]["questions"][0]["question"] = json!("Which fruit do you like?");
        assert_eq!(settles(&asked, 10, &other, 20), None);
        let mut no_questions = asked.clone();
        no_questions["tool_input"] = json!({});
        let mut ran_without = ran.clone();
        ran_without["tool_input"] = json!({"answers": {}});
        assert_eq!(settles(&no_questions, 10, &ran_without, 20), None);
    }
}
