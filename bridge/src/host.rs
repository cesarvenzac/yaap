//! Which app a Claude Code session runs in, from the hook's environment.
//!
//! Phase 0 showed the environment is the most reliable clue: the parent
//! process chain can stop early, while these variables are always set by the
//! app that started the session. The app may refine this with `claudePid`.

use serde_json::{Map, Value};

/// Environment variable → field name in the `host` object.
const CLUES: &[(&str, &str)] = &[
    ("__CFBundleIdentifier", "bundleId"),
    ("TERM_PROGRAM", "termProgram"),
    ("CLAUDE_CODE_ENTRYPOINT", "entrypoint"),
    ("ITERM_SESSION_ID", "itermSession"),
    ("TERM_SESSION_ID", "termSession"),
    ("TMUX_PANE", "tmuxPane"),
    ("CLAUDE_CODE_HOST_SESSION_ID", "hostSessionId"),
];

/// Builds the `host` object from a variable lookup (normally `std::env::var`).
pub fn host_clues<F: Fn(&str) -> Option<String>>(get: F) -> Value {
    let mut host = Map::new();
    for (var, field) in CLUES {
        if let Some(value) = get(var).filter(|v| !v.is_empty()) {
            host.insert((*field).to_string(), Value::String(value));
        }
    }
    if let Some(pid) = get("CLAUDE_PID").and_then(|v| v.trim().parse::<u64>().ok()) {
        host.insert("claudePid".to_string(), Value::from(pid));
    }
    let text = |field: &str| host.get(field).and_then(Value::as_str).map(str::to_string);
    if let Some(name) = app_name(text("bundleId"), text("termProgram"), text("entrypoint")) {
        host.insert("app".to_string(), Value::String(name));
    }
    Value::Object(host)
}

/// A friendly name for the app, e.g. "iTerm" or "Claude".
pub fn app_name(
    bundle_id: Option<String>,
    term_program: Option<String>,
    entrypoint: Option<String>,
) -> Option<String> {
    if entrypoint.as_deref() == Some("claude-desktop") {
        return Some("Claude".into());
    }
    // The app first: the VS Code extension also runs in Cursor and others.
    let known_bundle = bundle_id.as_deref().and_then(|id| match id {
        "com.anthropic.claudefordesktop" => Some("Claude"),
        "com.googlecode.iterm2" => Some("iTerm"),
        "com.apple.Terminal" => Some("Terminal"),
        "com.microsoft.VSCode" => Some("VS Code"),
        "com.mitchellh.ghostty" => Some("Ghostty"),
        "dev.warp.Warp-Stable" => Some("Warp"),
        "com.github.wez.wezterm" => Some("WezTerm"),
        "net.kovidgoyal.kitty" => Some("kitty"),
        "com.todesktop.230313mzl4w4u92" => Some("Cursor"),
        "dev.zed.Zed" => Some("Zed"),
        _ => None,
    });
    if let Some(name) = known_bundle {
        return Some(name.into());
    }
    if entrypoint.as_deref() == Some("claude-vscode") {
        return Some("VS Code".into());
    }
    if let Some(term) = term_program.filter(|t| !t.is_empty()) {
        let name = match term.as_str() {
            "iTerm.app" => "iTerm".to_string(),
            "Apple_Terminal" => "Terminal".to_string(),
            "vscode" => "VS Code".to_string(),
            "WarpTerminal" => "Warp".to_string(),
            "ghostty" => "Ghostty".to_string(),
            other => other.trim_end_matches(".app").to_string(),
        };
        return Some(name);
    }
    bundle_id.or(entrypoint)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn clues(vars: &[(&str, &str)]) -> Value {
        let map: HashMap<String, String> = vars.iter().map(|(k, v)| (k.to_string(), v.to_string())).collect();
        host_clues(|k| map.get(k).cloned())
    }

    #[test]
    fn iterm_as_recorded_in_phase_0() {
        let host = clues(&[
            ("__CFBundleIdentifier", "com.googlecode.iterm2"),
            ("TERM_PROGRAM", "iTerm.app"),
            ("CLAUDE_CODE_ENTRYPOINT", "cli"),
            ("ITERM_SESSION_ID", "w0t0p0:6FC2EE12"),
            ("CLAUDE_PID", "4242"),
        ]);
        assert_eq!(host["app"], "iTerm");
        assert_eq!(host["itermSession"], "w0t0p0:6FC2EE12");
        assert_eq!(host["claudePid"], 4242);
        assert_eq!(host["entrypoint"], "cli");
    }

    #[test]
    fn desktop_as_recorded_in_phase_0() {
        let host = clues(&[
            ("__CFBundleIdentifier", "com.anthropic.claudefordesktop"),
            ("CLAUDE_CODE_ENTRYPOINT", "claude-desktop"),
            ("CLAUDE_CODE_HOST_SESSION_ID", "local_abc"),
        ]);
        assert_eq!(host["app"], "Claude");
        assert_eq!(host["hostSessionId"], "local_abc");
    }

    #[test]
    fn the_extension_is_named_after_the_editor_it_runs_in() {
        let cursor = clues(&[("__CFBundleIdentifier", "com.todesktop.230313mzl4w4u92"), ("CLAUDE_CODE_ENTRYPOINT", "claude-vscode")]);
        assert_eq!(cursor["app"], "Cursor");
        let vscode = clues(&[("__CFBundleIdentifier", "com.microsoft.VSCode"), ("CLAUDE_CODE_ENTRYPOINT", "claude-vscode")]);
        assert_eq!(vscode["app"], "VS Code");
        // An editor Yaap doesn't know, or no app at all: still the extension.
        assert_eq!(clues(&[("__CFBundleIdentifier", "com.example.Editor"), ("CLAUDE_CODE_ENTRYPOINT", "claude-vscode")])["app"], "VS Code");
        assert_eq!(clues(&[("CLAUDE_CODE_ENTRYPOINT", "claude-vscode")])["app"], "VS Code");
    }

    #[test]
    fn unknown_terminal_falls_back_to_term_program() {
        assert_eq!(clues(&[("TERM_PROGRAM", "Hyper.app")])["app"], "Hyper");
        assert_eq!(clues(&[("TERM_PROGRAM", "Apple_Terminal")])["app"], "Terminal");
    }

    #[test]
    fn nothing_known_gives_no_app_and_skips_empty_values() {
        let host = clues(&[("TERM_PROGRAM", ""), ("CLAUDE_PID", "not a number")]);
        assert_eq!(host, Value::Object(Map::new()));
    }

    #[test]
    fn only_listed_variables_are_read() {
        let host = clues(&[("CLAUDE_CODE_OAUTH_TOKEN", "secret"), ("ANTHROPIC_API_KEY", "secret")]);
        assert!(!host.to_string().contains("secret"));
    }
}
