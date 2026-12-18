//! The bridge binary against a fake app: what it sends, and what it prints
//! for each reply.

#![cfg(unix)]

mod common;

use common::*;
use serde_json::{json, Value};
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixListener;
use std::sync::mpsc;
use std::time::Duration;

/// A fake app: accepts one connection, hands over the message it got, and
/// answers with `reply` (a closure of the message), or closes without one.
fn fake_app(socket: &std::path::Path, reply: impl FnOnce(&Value) -> Option<String> + Send + 'static) -> mpsc::Receiver<Value> {
    let listener = UnixListener::bind(socket).unwrap();
    let (tx, rx) = mpsc::channel();
    std::thread::spawn(move || {
        let (mut stream, _) = listener.accept().unwrap();
        let mut line = String::new();
        BufReader::new(stream.try_clone().unwrap()).read_line(&mut line).unwrap();
        let message: Value = serde_json::from_str(&line).unwrap();
        if let Some(text) = reply(&message) {
            stream.write_all(text.as_bytes()).unwrap();
            stream.write_all(b"\n").unwrap();
        }
        tx.send(message).unwrap();
    });
    rx
}

/// How a fake app answers a request.
type Reply = Box<dyn FnOnce(&Value) -> Option<String> + Send>;

fn decision(message: &Value, rest: Value) -> Option<String> {
    let mut d = json!({"type": "decision", "id": message["id"]});
    for (k, v) in rest.as_object().unwrap() {
        d[k] = v.clone();
    }
    Some(d.to_string())
}

fn permission_input() -> String {
    fixture("permission-request.bash.json").to_string()
}

fn question_input() -> Value {
    json!({"session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest",
        "tool_name": "AskUserQuestion",
        "tool_input": {"questions": [
            {"question": "Favourite colour?", "header": "Colour", "multiSelect": false,
             "options": [{"label": "Red", "description": ""}, {"label": "Green", "description": ""}]}]}})
}

#[test]
fn no_app_means_no_output_and_a_fast_exit() {
    let dir = TempDir::new();
    for command in ["permission", "question", "event"] {
        let (output, took) = run_bridge(&dir.socket(), &[command], &permission_input(), &[]);
        assert!(output.status.success(), "{command}");
        assert_eq!(stdout(&output), "", "{command}");
        assert!(took < Duration::from_secs(1), "{command} took {took:?}");
    }
}

#[test]
fn allow_prints_the_permission_decision() {
    let dir = TempDir::new();
    let got = fake_app(&dir.socket(), |m| decision(m, json!({"action": "allow"})));
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &permission_input(), &[]);
    assert!(output.status.success());
    let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
    assert_eq!(printed, json!({"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": {"behavior": "allow"}}}));
    let request = got.recv_timeout(Duration::from_secs(5)).unwrap();
    assert_eq!(request["type"], "request");
    assert_eq!(request["kind"], "permission");
    assert_eq!(request["v"], 1);
    assert_eq!(request["hook"], fixture("permission-request.bash.json"));
}

#[test]
fn request_carries_host_clues_and_never_secrets() {
    let dir = TempDir::new();
    let got = fake_app(&dir.socket(), |_| None);
    let env = [
        ("CLAUDE_CODE_ENTRYPOINT", "cli"),
        ("__CFBundleIdentifier", "com.googlecode.iterm2"),
        ("TERM_PROGRAM", "iTerm.app"),
        ("ITERM_SESSION_ID", "w0t0p0:ABC"),
        ("CLAUDE_PID", "4242"),
        ("CLAUDE_CODE_OAUTH_TOKEN", "secret-token"),
    ];
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &permission_input(), &env);
    assert_eq!(stdout(&output), "");
    let request = got.recv_timeout(Duration::from_secs(5)).unwrap();
    assert_eq!(request["host"]["app"], "iTerm");
    assert_eq!(request["host"]["itermSession"], "w0t0p0:ABC");
    assert_eq!(request["host"]["claudePid"], 4242);
    assert!(!request.to_string().contains("secret-token"));
}

#[test]
fn deny_prints_a_reason_for_claude() {
    let dir = TempDir::new();
    let _got = fake_app(&dir.socket(), |m| decision(m, json!({"action": "deny"})));
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &permission_input(), &[]);
    let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"], json!({"behavior": "deny", "message": "Denied in Yaap."}));
}

#[test]
fn always_allow_only_passes_claudes_own_rule_suggestions() {
    let dir = TempDir::new();
    let mut hook = fixture("permission-request.bash.json");
    let rule = json!({"type": "addRules", "rules": [{"toolName": "Bash", "ruleContent": "touch made-by-yaap.txt"}],
                      "behavior": "allow", "destination": "localSettings"});
    hook["permission_suggestions"].as_array_mut().unwrap().push(rule.clone());
    let set_mode = hook["permission_suggestions"][1].clone();
    let invented = json!({"type": "addRules", "rules": [{"toolName": "Bash"}], "behavior": "allow", "destination": "userSettings"});
    let sent = json!([rule, set_mode, invented]);
    let _got = fake_app(&dir.socket(), move |m| decision(m, json!({"action": "allow", "updatedPermissions": sent})));
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &hook.to_string(), &[]);
    let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"]["updatedPermissions"], json!([rule]));
}

#[test]
fn pass_wrong_id_garbage_and_silence_all_print_nothing() {
    let replies: Vec<Reply> = vec![
        Box::new(|m| decision(m, json!({"action": "pass"}))),
        Box::new(|_| Some(json!({"type": "decision", "id": "someone-else", "action": "allow"}).to_string())),
        Box::new(|_| Some("this is not json".into())),
        Box::new(|_| None),
    ];
    for reply in replies {
        let dir = TempDir::new();
        let _got = fake_app(&dir.socket(), reply);
        let (output, _) = run_bridge(&dir.socket(), &["permission"], &permission_input(), &[]);
        assert!(output.status.success());
        assert_eq!(stdout(&output), "");
    }
}

#[test]
fn answers_become_the_question_tools_input() {
    let dir = TempDir::new();
    let _got = fake_app(&dir.socket(), |m| decision(m, json!({"action": "answer", "answers": {"Favourite colour?": "Green"}})));
    let input = question_input();
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &input.to_string(), &[]);
    let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
    let spec = &printed["hookSpecificOutput"];
    assert_eq!(spec["hookEventName"], "PermissionRequest");
    assert_eq!(spec["decision"]["behavior"], "allow");
    assert_eq!(spec["decision"]["updatedInput"]["questions"], input["tool_input"]["questions"]);
    assert_eq!(spec["decision"]["updatedInput"]["answers"], json!({"Favourite colour?": "Green"}));
}

#[test]
fn questions_come_from_the_permission_request_in_every_app() {
    for app in ["cli", "claude-desktop"] {
        let env = [("CLAUDE_CODE_ENTRYPOINT", app)];
        // PreToolUse (plugin 0.1.0): Claude waits for it before it
        // takes an answer from its own screen, so the bridge doesn't even
        // connect, for a question or anything else.
        let dir = TempDir::new();
        let listener = UnixListener::bind(dir.socket()).unwrap();
        listener.set_nonblocking(true).unwrap();
        for input in [fixture("pre-tool-use.ask-user-question.json").to_string(), permission_input()] {
            let (output, took) = run_bridge(&dir.socket(), &["question"], &input, &env);
            assert!(output.status.success());
            assert_eq!(stdout(&output), "", "{app}");
            assert!(took < Duration::from_secs(2), "{app}");
        }
        assert!(listener.accept().is_err(), "the bridge should not have connected ({app})");
        // The PermissionRequest that follows (recorded) is a question card,
        // and its answer goes back as the request's decision.
        let dir = TempDir::new();
        let got = fake_app(&dir.socket(), |m| decision(m, json!({"action": "answer", "answers": {"Which colour do you like?": "Teal"}})));
        let asked = fixture("permission-request.ask-user-question.json");
        let (output, _) = run_bridge(&dir.socket(), &["permission"], &asked.to_string(), &env);
        let sent = got.recv_timeout(Duration::from_secs(5)).unwrap();
        assert_eq!(sent["kind"], "question", "{app}");
        let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
        let spec = &printed["hookSpecificOutput"];
        assert_eq!(spec["hookEventName"], "PermissionRequest", "{app}");
        assert_eq!(spec["decision"]["behavior"], "allow", "{app}");
        assert_eq!(spec["decision"]["updatedInput"], fixture("post-tool-use.ask-user-question.json")["tool_input"], "{app}");
    }
}

#[test]
fn a_request_carries_the_sessions_title() {
    let dir = TempDir::new();
    let transcript = dir.0.join("session.jsonl");
    std::fs::write(&transcript, [
        json!({"type": "user", "message": {"content": "a prompt"}}).to_string(),
        json!({"type": "ai-title", "aiTitle": "Fix the queue", "sessionId": "s1"}).to_string(),
    ].join("\n")).unwrap();
    let got = fake_app(&dir.socket(), |m| decision(m, json!({"action": "pass"})));
    let mut hook = fixture("permission-request.bash.json");
    hook["transcript_path"] = json!(transcript.to_str().unwrap());
    run_bridge(&dir.socket(), &["permission"], &hook.to_string(), &[]);
    let sent = got.recv_timeout(Duration::from_secs(5)).unwrap();
    assert_eq!(sent["sessionTitle"], "Fix the queue");
    // The recorded transcript path doesn't exist here: no title, no field.
    let dir = TempDir::new();
    let got = fake_app(&dir.socket(), |m| decision(m, json!({"action": "pass"})));
    run_bridge(&dir.socket(), &["permission"], &permission_input(), &[]);
    assert!(got.recv_timeout(Duration::from_secs(5)).unwrap().get("sessionTitle").is_none());
}

#[test]
fn events_are_sent_trimmed_and_never_wait() {
    let dir = TempDir::new();
    // The fake app never replies; the bridge must not wait for it.
    let got = fake_app(&dir.socket(), |_| None);
    let event = json!({"session_id": "s1", "hook_event_name": "PostToolUse", "tool_name": "Read",
        "tool_input": {"file_path": "/a"}, "tool_response": {"content": "big private file"}, "transcript_path": "/t"});
    let (output, took) = run_bridge(&dir.socket(), &["event"], &event.to_string(), &[("TERM_PROGRAM", "iTerm.app"), ("CLAUDE_CODE_ENTRYPOINT", "cli")]);
    assert_eq!(stdout(&output), "");
    assert!(took < Duration::from_secs(2));
    let message = got.recv_timeout(Duration::from_secs(5)).unwrap();
    assert_eq!(message["type"], "event");
    assert_eq!(message["hook"], json!({"session_id": "s1", "hook_event_name": "PostToolUse",
        "tool_name": "Read", "tool_input": {"file_path": "/a"}}));
    assert_eq!(message["host"]["app"], "iTerm");
}

#[test]
fn bad_input_and_unknown_commands_exit_quietly() {
    let dir = TempDir::new();
    for (args, input) in [(["permission"], "not json"), (["permission"], "[1,2]"), (["frobnicate"], "{}")] {
        let (output, _) = run_bridge(&dir.socket(), &args, input, &[]);
        assert!(output.status.success());
        assert_eq!(stdout(&output), "");
        assert_eq!(String::from_utf8_lossy(&output.stderr), "");
    }
}

#[test]
fn version_and_doctor_talk_to_people() {
    let dir = TempDir::new();
    let (output, _) = run_bridge(&dir.socket(), &["--version"], "", &[]);
    assert!(stdout(&output).starts_with("yaap-bridge "));
    let (output, _) = run_bridge(&dir.socket(), &["doctor"], "", &[]);
    assert!(stdout(&output).contains("isn't running"), "{}", stdout(&output));
}
