//! yaap-bridge: what Claude Code's hooks run (through the plugin's shim).
//!
//!   yaap-bridge permission   PermissionRequest: ask the app, print its decision
//!                            (for AskUserQuestion, a question: print the answers)
//!   yaap-bridge question     PreToolUse on AskUserQuestion, from plugin 0.1.0:
//!                            does nothing (see protocol::card_kind)
//!   yaap-bridge event        session events: tell the app, never wait, never print
//!   yaap-bridge doctor       check the setup (for people, not hooks)
//!   yaap-bridge --version
//!
//! The hook payload comes on stdin. Whatever happens, the bridge exits 0 and
//! prints either valid hook JSON or nothing; nothing means Claude Code shows
//! its own prompt, exactly as without Yaap.

use serde_json::Value;
use std::io::{Read, Write};
use yaap_bridge::protocol;
use yaap_bridge::{host, now_ms, paths, session, transport};

fn main() {
    let command = std::env::args().nth(1).unwrap_or_default();
    match command.as_str() {
        "--version" | "version" => println!("yaap-bridge {}", env!("CARGO_PKG_VERSION")),
        "doctor" => doctor(),
        _ => {
            // A bug must never reach Claude Code as a failed hook or stray output.
            std::panic::set_hook(Box::new(|info| log(&format!("panic: {info}"))));
            let _ = std::panic::catch_unwind(|| hook(&command));
        }
    }
}

fn hook(command: &str) {
    let mut input = String::new();
    if std::io::stdin().read_to_string(&mut input).is_err() {
        return;
    }
    let payload: Value = match serde_json::from_str(&input) {
        Ok(v @ Value::Object(_)) => v,
        _ => return log("stdin was not a JSON object"),
    };
    match command {
        "permission" => ask(&payload),
        // Plugin 0.1.0 still runs this on PreToolUse. Claude waits for that
        // hook, so it returns at once and says nothing.
        "question" => {}
        "event" => tell(&payload),
        other => log(&format!("unknown command {other:?}")),
    }
}

fn host_clues() -> Value {
    host::host_clues(|name| std::env::var(name).ok())
}

/// Sends a request and waits, as long as the hook's timeout allows, for the
/// app's decision.
fn ask(payload: &Value) {
    let kind = protocol::card_kind(payload);
    let Some(path) = paths::socket_path() else { return };
    let Ok(mut stream) = transport::connect(&path) else {
        return; // the app isn't running: Claude Code asks as usual
    };
    let id = format!("{:x}-{:x}", std::process::id(), now_ms());
    let title = payload["transcript_path"].as_str().and_then(|path| session::title(std::path::Path::new(path)));
    let request = protocol::request(&id, kind, payload, &host_clues(), title.as_deref(), now_ms());
    if transport::send(&mut stream, &request).is_err() {
        return;
    }
    let Some(line) = transport::read_line(&stream) else {
        return log("the app closed the connection without deciding");
    };
    let decision = protocol::parse_decision(&line, &id);
    if let Some(output) = protocol::hook_output(kind, payload, &decision) {
        let mut stdout = std::io::stdout().lock();
        let _ = writeln!(stdout, "{output}");
        let _ = stdout.flush();
    }
}

/// Sends a session event and returns at once.
fn tell(payload: &Value) {
    let Some(path) = paths::socket_path() else { return };
    if let Ok(mut stream) = transport::connect(&path) {
        let _ = transport::send(&mut stream, &protocol::event(payload, &host_clues(), now_ms()));
    }
}

/// Appends to the file named by YAAP_BRIDGE_LOG, if set. Off by default:
/// hook payloads are private.
fn log(message: &str) {
    if let Some(path) = std::env::var_os("YAAP_BRIDGE_LOG") {
        if let Ok(mut file) = std::fs::OpenOptions::new().create(true).append(true).open(path) {
            let _ = writeln!(file, "{} [{}] {message}", now_ms(), std::process::id());
        }
    }
}

fn doctor() {
    println!("yaap-bridge {}", env!("CARGO_PKG_VERSION"));
    match paths::socket_path() {
        None => println!("socket: none on this system yet"),
        Some(path) => {
            println!("socket: {}", path.display());
            if !path.exists() {
                println!("  not there: the Yaap app (or yaap-dev-app) isn't running");
            } else {
                match transport::connect(&path) {
                    Ok(mut stream) => {
                        // A doctor event lets the app show "bridge connected".
                        let event = serde_json::json!({"hook_event_name": "YaapDoctor"});
                        let _ = transport::send(&mut stream, &protocol::event(&event, &host_clues(), now_ms()));
                        println!("  connected: the app is listening");
                    }
                    Err(e) => println!("  can't connect ({e}): is the app running?"),
                }
            }
        }
    }
    println!("this terminal looks like: {}", host_clues());
}
