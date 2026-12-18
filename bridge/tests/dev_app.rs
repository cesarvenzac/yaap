//! The bridge and yaap-dev-app together: answering cards, and withdrawing
//! cards that were answered in Claude.

#![cfg(unix)]

mod common;

use common::*;
use serde_json::{json, Value};
use std::io::{BufRead, BufReader, Write};
use std::process::{Child, ChildStdin, Command, Output, Stdio};
use std::sync::mpsc;
use std::sync::{Arc, Mutex};
use std::time::Duration;

const WAIT: Duration = Duration::from_secs(10);

struct DevApp {
    child: Child,
    stdin: ChildStdin,
    lines: Arc<Mutex<Vec<String>>>,
}

impl DevApp {
    fn start(dir: &TempDir, args: &[&str]) -> DevApp {
        let mut child = Command::new(env!("CARGO_BIN_EXE_yaap-dev-app"))
            .args(args)
            .env("YAAP_SOCKET", dir.socket())
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::inherit())
            .spawn()
            .unwrap();
        let stdin = child.stdin.take().unwrap();
        let lines = Arc::new(Mutex::new(Vec::new()));
        let sink = lines.clone();
        let stdout = child.stdout.take().unwrap();
        std::thread::spawn(move || {
            for line in BufReader::new(stdout).lines().map_while(Result::ok) {
                sink.lock().unwrap().push(line);
            }
        });
        let socket = dir.socket();
        wait_until("the dev app to listen", WAIT, || socket.exists());
        DevApp { child, stdin, lines }
    }

    fn wait_for(&self, needle: &str) {
        wait_until(needle, WAIT, || self.lines.lock().unwrap().iter().any(|l| l.contains(needle)));
    }

    fn type_line(&mut self, text: &str) {
        writeln!(self.stdin, "{text}").unwrap();
        self.stdin.flush().unwrap();
    }

    fn output(&self) -> String {
        self.lines.lock().unwrap().join("\n")
    }
}

impl Drop for DevApp {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

/// Starts the bridge in the background; the receiver gets its output.
fn bridge_in_background(dir: &TempDir, args: &[&str], input: String) -> mpsc::Receiver<Output> {
    let mut child = bridge_command(&dir.socket(), args).spawn().unwrap();
    child.stdin.take().unwrap().write_all(input.as_bytes()).unwrap();
    let (tx, rx) = mpsc::channel();
    std::thread::spawn(move || tx.send(child.wait_with_output().unwrap()).unwrap());
    rx
}

fn permission() -> Value {
    let mut hook = fixture("permission-request.bash.json");
    hook["permission_suggestions"].as_array_mut().unwrap().insert(
        0,
        json!({"type": "addRules", "rules": [{"toolName": "Bash", "ruleContent": "touch made-by-yaap.txt"}],
               "behavior": "allow", "destination": "localSettings"}),
    );
    hook
}

fn event(name: &str, session: &str) -> String {
    json!({"session_id": session, "hook_event_name": name}).to_string()
}

#[test]
fn typing_a_allows() {
    let dir = TempDir::new();
    let mut app = DevApp::start(&dir, &[]);
    let done = bridge_in_background(&dir, &["permission"], permission().to_string());
    app.wait_for("Bash: touch made-by-yaap.txt");
    app.type_line("a");
    let output = done.recv_timeout(WAIT).unwrap();
    let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"], json!({"behavior": "allow"}));
}

#[test]
fn typing_1_allows_and_remembers_the_rule() {
    let dir = TempDir::new();
    let mut app = DevApp::start(&dir, &[]);
    let done = bridge_in_background(&dir, &["permission"], permission().to_string());
    app.wait_for("1) Always allow `touch made-by-yaap.txt` in this project (just you)");
    app.type_line("1");
    let printed: Value = serde_json::from_str(&stdout(&done.recv_timeout(WAIT).unwrap())).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"]["updatedPermissions"], json!([permission()["permission_suggestions"][0]]));
}

#[test]
fn a_stop_in_the_same_session_withdraws_the_card() {
    let dir = TempDir::new();
    let app = DevApp::start(&dir, &[]);
    let done = bridge_in_background(&dir, &["permission"], permission().to_string());
    app.wait_for("Bash: touch made-by-yaap.txt");
    let session = permission()["session_id"].as_str().unwrap().to_string();

    // Another session's events don't touch it.
    let (other, _) = run_bridge(&dir.socket(), &["event"], &event("Stop", "another-session"), &[]);
    assert!(other.status.success());
    app.wait_for("· Stop");
    assert!(done.recv_timeout(Duration::from_millis(300)).is_err(), "the card should still be waiting");

    // Its own session's Stop does: the waiting bridge exits with no output.
    run_bridge(&dir.socket(), &["event"], &event("Stop", &session), &[]);
    let output = done.recv_timeout(WAIT).unwrap();
    assert!(output.status.success());
    assert_eq!(stdout(&output), "");
    app.wait_for("withdrawn: the session moved on");
}

#[test]
fn the_same_call_running_withdraws_the_card() {
    let dir = TempDir::new();
    let app = DevApp::start(&dir, &[]);
    let hook = permission();
    let done = bridge_in_background(&dir, &["permission"], hook.to_string());
    app.wait_for("Bash: touch made-by-yaap.txt");
    let ran = json!({"session_id": hook["session_id"], "hook_event_name": "PostToolUse", "tool_name": "Bash",
                     "tool_input": hook["tool_input"], "tool_response": {"stdout": ""}});
    run_bridge(&dir.socket(), &["event"], &ran.to_string(), &[]);
    assert_eq!(stdout(&done.recv_timeout(WAIT).unwrap()), "");
    app.wait_for("withdrawn: it ran");
}

#[test]
fn a_killed_hook_withdraws_the_card() {
    let dir = TempDir::new();
    let app = DevApp::start(&dir, &[]);
    let mut child = bridge_command(&dir.socket(), &["permission"]).spawn().unwrap();
    child.stdin.take().unwrap().write_all(permission().to_string().as_bytes()).unwrap();
    app.wait_for("Bash: touch made-by-yaap.txt");
    child.kill().unwrap();
    child.wait().unwrap();
    app.wait_for("withdrawn: the hook ended");
}

#[test]
fn questions_are_answered_by_number_or_text() {
    let dir = TempDir::new();
    let mut app = DevApp::start(&dir, &[]);
    let hook = json!({"session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest",
        "tool_name": "AskUserQuestion",
        "tool_input": {"questions": [
            {"question": "Favourite colour?", "header": "Colour", "multiSelect": false,
             "options": [{"label": "Red", "description": ""}, {"label": "Green", "description": ""}]},
            {"question": "Which fruits?", "header": "Fruit", "multiSelect": true,
             "options": [{"label": "Apple", "description": ""}, {"label": "Banana", "description": ""}, {"label": "Cherry", "description": ""}]},
            {"question": "Anything else?", "header": "Else", "multiSelect": false,
             "options": [{"label": "No", "description": ""}]}]}});
    let done = bridge_in_background(&dir, &["permission"], hook.to_string());
    app.wait_for("Which fruits? (several allowed): Apple | Banana | Cherry");
    app.type_line("a");
    app.type_line("2");
    app.type_line("1, 3");
    app.type_line("Mangoes, please");
    let printed: Value = serde_json::from_str(&stdout(&done.recv_timeout(WAIT).unwrap())).unwrap();
    assert_eq!(
        printed["hookSpecificOutput"]["decision"]["updatedInput"]["answers"],
        json!({"Favourite colour?": "Green", "Which fruits?": "Apple, Cherry", "Anything else?": "Mangoes, please"})
    );
}

#[test]
fn cards_queue_and_are_answered_oldest_first() {
    let dir = TempDir::new();
    let mut app = DevApp::start(&dir, &[]);
    let first = bridge_in_background(&dir, &["permission"], permission().to_string());
    app.wait_for("┌ #1");
    let mut second_hook = permission();
    second_hook["tool_input"]["command"] = json!("touch second.txt");
    let second = bridge_in_background(&dir, &["permission"], second_hook.to_string());
    app.wait_for("(queued)");
    app.type_line("d");
    let printed: Value = serde_json::from_str(&stdout(&first.recv_timeout(WAIT).unwrap())).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"]["behavior"], "deny");
    app.type_line("a");
    let printed: Value = serde_json::from_str(&stdout(&second.recv_timeout(WAIT).unwrap())).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"]["behavior"], "allow");
    assert!(app.output().contains("touch second.txt"));
}

#[test]
fn the_desktop_apps_own_tools_go_to_claude() {
    let dir = TempDir::new();
    let app = DevApp::start(&dir, &["--auto", "allow"]);
    let mut hook = permission();
    hook["tool_name"] = json!("mcp__ccd_session__start_session");
    hook["tool_input"] = json!({"title": "A task"});
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &hook.to_string(), &[]);
    assert_eq!(stdout(&output), "", "even in --auto allow, these are Claude's to ask");
    app.wait_for("→ pass (the Desktop app's own tool)");
}

#[test]
fn auto_mode_and_the_log() {
    let dir = TempDir::new();
    let log = dir.0.join("log.jsonl");
    let _app = DevApp::start(&dir, &["--auto", "allow", "--log", log.to_str().unwrap()]);
    let (output, _) = run_bridge(&dir.socket(), &["permission"], &permission().to_string(), &[]);
    let printed: Value = serde_json::from_str(&stdout(&output)).unwrap();
    assert_eq!(printed["hookSpecificOutput"]["decision"]["behavior"], "allow");
    run_bridge(&dir.socket(), &["event"], &event("Stop", "s1"), &[]);
    wait_until("the log to have three whole lines", WAIT, || {
        std::fs::read_to_string(&log).map(|t| t.ends_with('\n') && t.lines().count() >= 3).unwrap_or(false)
    });
    let directions: Vec<String> = std::fs::read_to_string(&log)
        .unwrap()
        .lines()
        .map(|l| serde_json::from_str::<Value>(l).unwrap()["dir"].as_str().unwrap().to_string())
        .collect();
    assert_eq!(directions, ["in", "out", "in"]);
}

#[test]
fn a_second_app_refuses_to_start() {
    let dir = TempDir::new();
    let _first = DevApp::start(&dir, &[]);
    let output = Command::new(env!("CARGO_BIN_EXE_yaap-dev-app"))
        .env("YAAP_SOCKET", dir.socket())
        .stdin(Stdio::null())
        .output()
        .unwrap();
    assert!(!output.status.success());
    assert!(String::from_utf8_lossy(&output.stderr).contains("already listening"));
}
