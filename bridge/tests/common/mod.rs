//! Helpers for the integration tests: temp folders, running the binaries.

#![allow(dead_code)]

use serde_json::Value;
use std::io::Write;
use std::path::PathBuf;
use std::process::{Command, Output, Stdio};
use std::sync::atomic::{AtomicU32, Ordering};
use std::time::{Duration, Instant};

static COUNTER: AtomicU32 = AtomicU32::new(0);

/// A fresh folder for one test, removed when dropped.
pub struct TempDir(pub PathBuf);

impl TempDir {
    pub fn new() -> TempDir {
        // Short path: Unix socket paths are limited to about 100 bytes.
        let n = COUNTER.fetch_add(1, Ordering::SeqCst);
        let dir = std::env::temp_dir().join(format!("yb-{}-{n}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        TempDir(dir)
    }

    pub fn socket(&self) -> PathBuf {
        self.0.join("y.sock")
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

pub fn fixture(name: &str) -> Value {
    let path = format!("{}/../protocol/fixtures/{name}", env!("CARGO_MANIFEST_DIR"));
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}

pub fn bridge_command(socket: &PathBuf, args: &[&str]) -> Command {
    let mut command = Command::new(env!("CARGO_BIN_EXE_yaap-bridge"));
    command
        .args(args)
        .env("YAAP_SOCKET", socket)
        .env_remove("YAAP_BRIDGE_LOG");
    // Host clues come from the terminal running the tests; clear them so the
    // results don't depend on it (each test sets the ones it needs).
    for var in ["__CFBundleIdentifier", "TERM_PROGRAM", "ITERM_SESSION_ID", "TERM_SESSION_ID", "TMUX_PANE",
                "CLAUDE_CODE_HOST_SESSION_ID", "CLAUDE_PID"] {
        command.env_remove(var);
    }
    command
        // Tests say which app they pretend to be: the Desktop app by default.
        .env("CLAUDE_CODE_ENTRYPOINT", "claude-desktop")
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    command
}

/// Runs the bridge to completion with `input` on stdin.
pub fn run_bridge(socket: &PathBuf, args: &[&str], input: &str, env: &[(&str, &str)]) -> (Output, Duration) {
    let start = Instant::now();
    let mut command = bridge_command(socket, args);
    for (k, v) in env {
        command.env(k, v);
    }
    let mut child = command.spawn().unwrap();
    child.stdin.take().unwrap().write_all(input.as_bytes()).unwrap();
    let output = child.wait_with_output().unwrap();
    (output, start.elapsed())
}

pub fn stdout(output: &Output) -> String {
    String::from_utf8_lossy(&output.stdout).to_string()
}

pub fn wait_until(what: &str, timeout: Duration, mut done: impl FnMut() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(start.elapsed() < timeout, "timed out waiting for {what}");
        std::thread::sleep(Duration::from_millis(20));
    }
}
