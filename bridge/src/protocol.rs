//! Messages between the bridge and the app, and the hook output the bridge
//! prints. See protocol/README.md.

use serde_json::{json, Map, Value};

/// Protocol version carried in every bridge → app message.
pub const VERSION: u64 = 1;

/// What Claude tells the hook when you deny in Yaap without a reason.
pub const DEFAULT_DENY_MESSAGE: &str = "Denied in Yaap.";

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    /// From `PermissionRequest`.
    Permission,
    /// `AskUserQuestion`, from its `PermissionRequest` (see [`card_kind`]).
    Question,
}

impl Kind {
    pub fn as_str(self) -> &'static str {
        match self {
            Kind::Permission => "permission",
            Kind::Question => "question",
        }
    }

    pub fn parse(text: &str) -> Option<Kind> {
        match text {
            "permission" => Some(Kind::Permission),
            "question" => Some(Kind::Question),
            _ => None,
        }
    }
}

/// A request the app shows as a card. The hook payload goes unchanged: the
/// app needs `tool_input` for its preview. `session_title` is the session's
/// title from its transcript ([`crate::session::title`]), if it has one.
pub fn request(id: &str, kind: Kind, hook: &Value, host: &Value, session_title: Option<&str>, sent_at: u64) -> Value {
    let mut message = json!({
        "type": "request",
        "v": VERSION,
        "id": id,
        "kind": kind.as_str(),
        "sentAt": sent_at,
        "hook": hook,
        "host": host,
        "bridge": env!("CARGO_PKG_VERSION"),
    });
    if let Some(title) = session_title {
        message["sessionTitle"] = json!(title);
    }
    message
}

/// The fields of a session event the app needs. Everything else (tool
/// output, prompts, Claude's replies, transcript paths) stays out of the app:
/// it is private, and tool output can be megabytes.
pub const EVENT_FIELDS: &[&str] = &[
    "session_id",
    "cwd",
    "hook_event_name",
    "permission_mode",
    "tool_name",
    "tool_input",
    "tool_use_id",
    "notification_type",
    "source",
    "reason",
];

/// A session event (`PostToolUse`, `Stop`, …). The app uses these to withdraw
/// cards answered elsewhere and to show which sessions are busy.
pub fn event(hook: &Value, host: &Value, sent_at: u64) -> Value {
    let mut kept = Map::new();
    if let Some(fields) = hook.as_object() {
        for name in EVENT_FIELDS {
            if let Some(value) = fields.get(*name) {
                kept.insert((*name).to_string(), value.clone());
            }
        }
    }
    json!({
        "type": "event",
        "v": VERSION,
        "sentAt": sent_at,
        "hook": kept,
        "host": host,
        "bridge": env!("CARGO_PKG_VERSION"),
    })
}

/// The app's answer to a request.
#[derive(Debug, Clone, PartialEq)]
pub enum Decision {
    Allow { updated_permissions: Vec<Value> },
    Deny { message: Option<String> },
    Answer { answers: Map<String, Value> },
    /// Let Claude Code show its own prompt (also: anything unexpected).
    Pass,
}

/// Builds the app → bridge message for a decision.
pub fn decision_message(id: &str, decision: &Decision) -> Value {
    match decision {
        Decision::Allow { updated_permissions } if !updated_permissions.is_empty() => {
            json!({"type": "decision", "id": id, "action": "allow", "updatedPermissions": updated_permissions})
        }
        Decision::Allow { .. } => json!({"type": "decision", "id": id, "action": "allow"}),
        Decision::Deny { message: Some(m) } => json!({"type": "decision", "id": id, "action": "deny", "message": m}),
        Decision::Deny { message: None } => json!({"type": "decision", "id": id, "action": "deny"}),
        Decision::Answer { answers } => json!({"type": "decision", "id": id, "action": "answer", "answers": answers}),
        Decision::Pass => json!({"type": "decision", "id": id, "action": "pass"}),
    }
}

/// Reads the app's reply. Anything malformed, or meant for another request,
/// is `Pass`.
pub fn parse_decision(line: &str, id: &str) -> Decision {
    let message: Value = match serde_json::from_str(line.trim()) {
        Ok(v) => v,
        Err(_) => return Decision::Pass,
    };
    if message["type"] != "decision" || message["id"] != id {
        return Decision::Pass;
    }
    match message["action"].as_str() {
        Some("allow") => Decision::Allow {
            updated_permissions: message["updatedPermissions"].as_array().cloned().unwrap_or_default(),
        },
        Some("deny") => Decision::Deny {
            message: message["message"].as_str().map(str::to_string),
        },
        Some("answer") => match message["answers"].as_object() {
            Some(answers) => Decision::Answer { answers: answers.clone() },
            None => Decision::Pass,
        },
        _ => Decision::Pass,
    }
}

/// Which card a `PermissionRequest` becomes. One for `AskUserQuestion` is a
/// question: Claude sends it while its own question screen shows, in the
/// terminal (Sprint 1, Nov 28) and in the Desktop app (Nov 29), so the first
/// answer wins. An answer goes back in `updatedInput`.
///
/// Yaap never takes a question from `PreToolUse`: Claude waits for that hook
/// before it takes an answer from its own screen (the terminal shows only
/// "running PreToolUse hook"; the Desktop app's Approve button keeps loading),
/// so it would hold Claude back (rule 6).
pub fn card_kind(hook: &Value) -> Kind {
    if is_question(hook) {
        Kind::Question
    } else {
        Kind::Permission
    }
}

/// True if this hook payload is a question Yaap can answer.
pub fn is_question(hook: &Value) -> bool {
    hook["tool_name"] == "AskUserQuestion"
        && hook["tool_input"]["questions"].as_array().is_some_and(|q| !q.is_empty())
}

/// Tools the Claude desktop app runs for itself (`mcp__ccd_*`, such as
/// `mcp__ccd_turn__wrap_up`). They have their own UI in the Desktop app, so
/// the app answers their requests with `pass` (Claude asks as usual) and
/// leaves them out of its session list.
pub fn is_host_internal_tool(hook: &Value) -> bool {
    hook["tool_name"].as_str().is_some_and(|name| name.starts_with("mcp__ccd_"))
}

/// The "always allow" options Yaap may offer: Claude's own `addRules`
/// suggestions. Mode switches (`setMode`) are left out: Phase 0 showed the
/// Desktop app ignores them when they come from a hook.
pub fn always_allow_options(hook: &Value) -> Vec<Value> {
    hook["permission_suggestions"]
        .as_array()
        .map(|all| all.iter().filter(|s| s["type"] == "addRules").cloned().collect())
        .unwrap_or_default()
}

/// What the hook prints for a decision. `None` means print nothing, so
/// Claude Code shows its own prompt.
pub fn hook_output(kind: Kind, hook: &Value, decision: &Decision) -> Option<Value> {
    match (kind, decision) {
        (Kind::Permission, Decision::Allow { updated_permissions }) => {
            let allowed = always_allow_options(hook);
            let kept: Vec<Value> = updated_permissions.iter().filter(|p| allowed.contains(p)).cloned().collect();
            let mut decision = json!({"behavior": "allow"});
            if !kept.is_empty() {
                decision["updatedPermissions"] = Value::Array(kept);
            }
            Some(json!({"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": decision}}))
        }
        (Kind::Permission, Decision::Deny { message }) => {
            let message = message
                .as_deref()
                .map(str::trim)
                .filter(|m| !m.is_empty())
                .unwrap_or(DEFAULT_DENY_MESSAGE);
            Some(json!({"hookSpecificOutput": {"hookEventName": "PermissionRequest",
                "decision": {"behavior": "deny", "message": message}}}))
        }
        (Kind::Question, Decision::Answer { answers }) => {
            // Only a question's own PermissionRequest can take its answers.
            if !is_question(hook) || hook["hook_event_name"] != "PermissionRequest" {
                return None;
            }
            let input = hook["tool_input"].as_object()?;
            let mut kept = Map::new();
            for question in input.get("questions")?.as_array()? {
                let text = question["question"].as_str()?;
                let answer = answers.get(text)?.as_str()?.trim();
                if answer.is_empty() {
                    return None; // every question needs an answer
                }
                kept.insert(text.to_string(), Value::String(answer.to_string()));
            }
            // updatedInput replaces the whole input: keep what Claude sent.
            let mut updated = input.clone();
            updated.insert("answers".to_string(), Value::Object(kept));
            Some(json!({"hookSpecificOutput": {"hookEventName": "PermissionRequest",
                "decision": {"behavior": "allow", "updatedInput": updated}}}))
        }
        _ => None,
    }
}

/// Plain words for an "always allow" option, e.g.
/// "Always allow `touch test.txt` in this project (just you)".
pub fn describe_always_allow(option: &Value) -> String {
    let rules: Vec<String> = option["rules"]
        .as_array()
        .map(|rules| {
            rules
                .iter()
                .map(|r| rule_words(r["toolName"].as_str().unwrap_or("?"), r["ruleContent"].as_str()))
                .collect()
        })
        .unwrap_or_default();
    let scope = match option["destination"].as_str() {
        Some("session") => "for this session",
        Some("localSettings") => "in this project (just you)",
        Some("projectSettings") => "in this project (shared with the team)",
        Some("userSettings") => "in all your projects",
        _ => "",
    };
    let verb = match option["behavior"].as_str() {
        Some("deny") => "Always deny",
        Some("ask") => "Always ask for",
        _ => "Always allow",
    };
    format!("{verb} {} {scope}", rules.join(", ")).trim_end().to_string()
}

/// One rule in plain words; code (a command, a path, a domain) in backticks.
/// - `Bash(npm test)`: `` `npm test` ``
/// - `Read(//etc/**)`: reading anything in `` `/etc` `` (`//` starts an
///   absolute path in Claude's rules); `Edit(src/**)`: editing anything in
///   `` `src` ``; `Write(./notes.txt)`: writing `` `notes.txt` ``
/// - `WebFetch(domain:example.com)`: fetching pages from `` `example.com` ``
/// - `WebSearch`: web searches
/// - anything else: `Tool(content)`, or "every Tool call"
pub fn rule_words(tool: &str, content: Option<&str>) -> String {
    let path_verb = match tool {
        "Read" => Some("reading"),
        "Edit" => Some("editing"),
        "Write" => Some("writing"),
        _ => None,
    };
    match (content, path_verb) {
        (Some(command), _) if tool == "Bash" => format!("`{command}`"),
        (Some(path), Some(verb)) => {
            let path = path.strip_prefix("//").map(|rest| format!("/{rest}")).unwrap_or_else(|| path.to_string());
            let path = path.strip_prefix("./").map(str::to_string).unwrap_or(path);
            match path.strip_suffix("/**") {
                Some(folder) if !folder.is_empty() => format!("{verb} anything in `{folder}`"),
                _ => format!("{verb} `{path}`"),
            }
        }
        (Some(content), None) if tool == "WebFetch" && content.starts_with("domain:") => {
            format!("fetching pages from `{}`", &content["domain:".len()..])
        }
        (None, _) if tool == "WebSearch" => "web searches".to_string(),
        (Some(content), None) => format!("{tool}({content})"),
        (None, _) => format!("every {tool} call"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fixture(name: &str) -> Value {
        let path = format!("{}/../protocol/fixtures/{name}", env!("CARGO_MANIFEST_DIR"));
        serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
    }

    fn permission_hook() -> Value {
        let mut hook = fixture("permission-request.bash.json");
        hook["permission_suggestions"] = json!([
            {"type": "addRules", "rules": [{"toolName": "Bash", "ruleContent": "touch made-by-yaap.txt"}],
             "behavior": "allow", "destination": "localSettings"},
            {"type": "addDirectories", "directories": ["/Users/you/demo"], "destination": "session"},
            {"type": "setMode", "mode": "acceptEdits", "destination": "session"}
        ]);
        hook
    }

    fn question_hook() -> Value {
        json!({
            "session_id": "s1", "hook_event_name": "PermissionRequest", "tool_name": "AskUserQuestion",
            "tool_input": {"questions": [
                {"question": "Favourite colour?", "header": "Colour", "multiSelect": false,
                 "options": [{"label": "Red", "description": ""}, {"label": "Green", "description": ""}]},
                {"question": "Which fruits?", "header": "Fruit", "multiSelect": true,
                 "options": [{"label": "Apple", "description": ""}, {"label": "Cherry", "description": ""}]}
            ]}
        })
    }

    #[test]
    fn allow() {
        let out = hook_output(Kind::Permission, &permission_hook(), &Decision::Allow { updated_permissions: vec![] });
        assert_eq!(out, Some(json!({"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": {"behavior": "allow"}}})));
    }

    #[test]
    fn allow_keeps_only_claudes_add_rules_suggestions() {
        let hook = permission_hook();
        let suggestions = hook["permission_suggestions"].as_array().unwrap().clone();
        let invented = json!({"type": "addRules", "rules": [{"toolName": "Bash"}], "behavior": "allow", "destination": "userSettings"});
        let decision = Decision::Allow { updated_permissions: vec![suggestions[0].clone(), suggestions[2].clone(), invented] };
        let out = hook_output(Kind::Permission, &hook, &decision).unwrap();
        assert_eq!(out["hookSpecificOutput"]["decision"]["updatedPermissions"], json!([suggestions[0]]));
    }

    #[test]
    fn allow_with_only_invalid_rules_is_a_plain_allow() {
        let hook = permission_hook();
        let set_mode = hook["permission_suggestions"][2].clone();
        let out = hook_output(Kind::Permission, &hook, &Decision::Allow { updated_permissions: vec![set_mode] }).unwrap();
        assert_eq!(out["hookSpecificOutput"]["decision"], json!({"behavior": "allow"}));
    }

    #[test]
    fn deny_with_and_without_a_message() {
        let hook = permission_hook();
        let out = hook_output(Kind::Permission, &hook, &Decision::Deny { message: Some(" Not now ".into()) }).unwrap();
        assert_eq!(out["hookSpecificOutput"]["decision"], json!({"behavior": "deny", "message": "Not now"}));
        let out = hook_output(Kind::Permission, &hook, &Decision::Deny { message: Some("  ".into()) }).unwrap();
        assert_eq!(out["hookSpecificOutput"]["decision"]["message"], DEFAULT_DENY_MESSAGE);
    }

    #[test]
    fn pass_and_mismatched_decisions_print_nothing() {
        let p = permission_hook();
        let q = question_hook();
        assert_eq!(hook_output(Kind::Permission, &p, &Decision::Pass), None);
        assert_eq!(hook_output(Kind::Question, &q, &Decision::Pass), None);
        assert_eq!(hook_output(Kind::Question, &q, &Decision::Allow { updated_permissions: vec![] }), None);
        assert_eq!(hook_output(Kind::Question, &q, &Decision::Deny { message: None }), None);
        assert_eq!(hook_output(Kind::Permission, &p, &Decision::Answer { answers: Map::new() }), None);
    }

    #[test]
    fn answers_keep_the_questions_and_every_field() {
        let hook = question_hook();
        let answers = json!({"Favourite colour?": "Green", "Which fruits?": "Apple, Cherry", "Not asked?": "x"});
        let out = hook_output(Kind::Question, &hook, &Decision::Answer { answers: answers.as_object().unwrap().clone() }).unwrap();
        let spec = &out["hookSpecificOutput"];
        assert_eq!(spec["hookEventName"], "PermissionRequest");
        assert_eq!(spec["decision"]["behavior"], "allow");
        assert_eq!(spec["decision"]["updatedInput"]["questions"], hook["tool_input"]["questions"]);
        assert_eq!(spec["decision"]["updatedInput"]["answers"], json!({"Favourite colour?": "Green", "Which fruits?": "Apple, Cherry"}));
    }

    #[test]
    fn a_question_from_pre_tool_use_is_never_answered() {
        // Claude waits for that hook before it takes an answer from its own
        // screen, so answering there would hold it back (rule 6).
        let hook = fixture("pre-tool-use.ask-user-question.json");
        let text = hook["tool_input"]["questions"][0]["question"].as_str().unwrap().to_string();
        let answers = json!({text: "Teal"}).as_object().unwrap().clone();
        assert_eq!(hook_output(Kind::Question, &hook, &Decision::Answer { answers }), None);
    }

    #[test]
    fn a_missing_or_empty_answer_prints_nothing() {
        let hook = question_hook();
        let partial = json!({"Favourite colour?": "Green"});
        assert_eq!(hook_output(Kind::Question, &hook, &Decision::Answer { answers: partial.as_object().unwrap().clone() }), None);
        let empty = json!({"Favourite colour?": "Green", "Which fruits?": " "});
        assert_eq!(hook_output(Kind::Question, &hook, &Decision::Answer { answers: empty.as_object().unwrap().clone() }), None);
    }

    #[test]
    fn parse_decision_accepts_only_this_request() {
        assert_eq!(parse_decision(r#"{"type":"decision","id":"a","action":"allow"}"#, "a"), Decision::Allow { updated_permissions: vec![] });
        assert_eq!(parse_decision(r#"{"type":"decision","id":"b","action":"allow"}"#, "a"), Decision::Pass);
        assert_eq!(parse_decision(r#"{"type":"decision","id":"a","action":"approve"}"#, "a"), Decision::Pass);
        assert_eq!(parse_decision(r#"{"type":"decision","id":"a","action":"answer"}"#, "a"), Decision::Pass);
        assert_eq!(parse_decision("not json", "a"), Decision::Pass);
        assert_eq!(parse_decision(r#"{"type":"decision","id":"a","action":"deny","message":"No"}"#, "a"), Decision::Deny { message: Some("No".into()) });
    }

    #[test]
    fn decision_messages_round_trip() {
        let rule = json!({"type": "addRules", "rules": [], "behavior": "allow", "destination": "session"});
        let answers = json!({"Q?": "A"}).as_object().unwrap().clone();
        for decision in [
            Decision::Allow { updated_permissions: vec![] },
            Decision::Allow { updated_permissions: vec![rule] },
            Decision::Deny { message: None },
            Decision::Deny { message: Some("No".into()) },
            Decision::Answer { answers },
            Decision::Pass,
        ] {
            let line = decision_message("x", &decision).to_string();
            assert_eq!(parse_decision(&line, "x"), decision);
        }
    }

    #[test]
    fn events_drop_private_and_large_fields() {
        let hook = json!({"session_id": "s1", "hook_event_name": "PostToolUse", "tool_name": "Read",
            "tool_input": {"file_path": "/a"}, "tool_response": {"content": "secret file"},
            "transcript_path": "/t", "prompt": "my prompt", "last_assistant_message": "hi"});
        let message = event(&hook, &json!({}), 5);
        assert_eq!(message["hook"], json!({"session_id": "s1", "hook_event_name": "PostToolUse",
            "tool_name": "Read", "tool_input": {"file_path": "/a"}}));
        assert_eq!(message["type"], "event");
        assert_eq!(message["sentAt"], 5);
    }

    #[test]
    fn request_carries_the_whole_hook() {
        let hook = permission_hook();
        let message = request("id1", Kind::Permission, &hook, &json!({"app": "iTerm"}), None, 7);
        assert_eq!(message["hook"], hook);
        assert_eq!(message["v"], VERSION);
        assert_eq!(message["kind"], "permission");
        assert_eq!(message["host"]["app"], "iTerm");
        assert!(message.get("sessionTitle").is_none(), "no title, no field");
        let titled = request("id1", Kind::Permission, &hook, &json!({}), Some("Fix the queue"), 7);
        assert_eq!(titled["sessionTitle"], "Fix the queue");
    }

    #[test]
    fn a_permission_request_for_a_question_is_a_question_card() {
        let asked = fixture("permission-request.ask-user-question.json");
        assert_eq!(card_kind(&asked), Kind::Question);
        assert_eq!(card_kind(&permission_hook()), Kind::Permission);
        assert_eq!(card_kind(&question_hook()), Kind::Question);
        // A malformed question stays an ordinary permission card.
        let mut empty = asked.clone();
        empty["tool_input"]["questions"] = json!([]);
        assert_eq!(card_kind(&empty), Kind::Permission);
    }

    #[test]
    fn answers_to_a_permission_request_go_back_as_its_decision() {
        let asked = fixture("permission-request.ask-user-question.json");
        let answers = json!({"Which colour do you like?": "Teal"});
        let out = hook_output(Kind::Question, &asked, &Decision::Answer { answers: answers.as_object().unwrap().clone() }).unwrap();
        let spec = &out["hookSpecificOutput"];
        assert_eq!(spec["hookEventName"], "PermissionRequest");
        assert_eq!(spec["decision"]["behavior"], "allow");
        assert_eq!(spec["decision"]["updatedInput"]["questions"], asked["tool_input"]["questions"]);
        assert_eq!(spec["decision"]["updatedInput"]["answers"], answers);
        // This is the input Claude ran the tool with (recorded).
        let ran = fixture("post-tool-use.ask-user-question.json");
        assert_eq!(spec["decision"]["updatedInput"], ran["tool_input"]);
        // Answer in Claude, or a half-answered card: Claude asks as usual.
        assert_eq!(hook_output(Kind::Question, &asked, &Decision::Pass), None);
        assert_eq!(hook_output(Kind::Question, &asked, &Decision::Answer { answers: Map::new() }), None);
    }

    #[test]
    fn questions_are_recognised() {
        assert!(is_question(&question_hook()));
        assert!(is_question(&fixture("pre-tool-use.ask-user-question.json")));
        assert!(is_question(&fixture("permission-request.ask-user-question.json")));
        assert!(!is_question(&permission_hook()));
        assert!(!is_question(&json!({"tool_name": "AskUserQuestion", "tool_input": {"questions": []}})));
    }

    #[test]
    fn the_desktop_apps_own_tools_are_recognised() {
        assert!(is_host_internal_tool(&json!({"tool_name": "mcp__ccd_turn__wrap_up"})));
        assert!(is_host_internal_tool(&json!({"tool_name": "mcp__ccd_session__start_session"})));
        assert!(!is_host_internal_tool(&json!({"tool_name": "mcp__github__get_issue"})));
        assert!(!is_host_internal_tool(&json!({"tool_name": "Bash"})));
        assert!(!is_host_internal_tool(&json!({})));
    }

    #[test]
    fn always_allow_options_and_wording() {
        let options = always_allow_options(&permission_hook());
        assert_eq!(options.len(), 1);
        assert_eq!(describe_always_allow(&options[0]), "Always allow `touch made-by-yaap.txt` in this project (just you)");
        let web = json!({"type": "addRules", "rules": [{"toolName": "WebFetch", "ruleContent": "domain:example.com"}],
            "behavior": "allow", "destination": "userSettings"});
        assert_eq!(describe_always_allow(&web), "Always allow fetching pages from `example.com` in all your projects");
        let any = json!({"type": "addRules", "rules": [{"toolName": "mcp__github__get_issue"}], "behavior": "allow", "destination": "session"});
        assert_eq!(describe_always_allow(&any), "Always allow every mcp__github__get_issue call for this session");
    }

    #[test]
    fn paths_fetches_and_searches_in_plain_words() {
        assert_eq!(rule_words("Read", Some("//etc/**")), "reading anything in `/etc`");
        assert_eq!(rule_words("Edit", Some("src/**")), "editing anything in `src`");
        assert_eq!(rule_words("Write", Some("./notes.txt")), "writing `notes.txt`");
        assert_eq!(rule_words("Read", Some("~/.zshrc")), "reading `~/.zshrc`");
        assert_eq!(rule_words("Read", Some("**")), "reading `**`");
        assert_eq!(rule_words("WebFetch", Some("domain:example.com")), "fetching pages from `example.com`");
        assert_eq!(rule_words("WebSearch", None), "web searches");
        assert_eq!(rule_words("Bash", Some("npm test")), "`npm test`");
        assert_eq!(rule_words("Grep", Some("x")), "Grep(x)");
        assert_eq!(rule_words("Read", None), "every Read call");
        // As recorded (CLI 2.1.332): reading /etc/hosts suggests two folders.
        let read = fixture("permission-request.read.json");
        let texts: Vec<String> = always_allow_options(&read).iter().map(describe_always_allow).collect();
        assert_eq!(texts, ["Always allow reading anything in `/etc` for this session", "Always allow reading anything in `/private/etc` for this session"]);
    }
}
