import Foundation

/// The app a Claude Code session runs in, from the request's `host` clues
/// (bridge/src/host.rs). "Answer in Claude" brings it forward.
public enum SessionHost {
    /// The bundle ID to open, or nil if the clues don't say.
    public static func bundleID(for host: JSON) -> String? {
        // The Desktop app runs its own nested Claude Code; open the app itself.
        if host["entrypoint"] == "claude-desktop" { return "com.anthropic.claudefordesktop" }
        if let id = host["bundleId"].string, !id.isEmpty { return id }
        switch host["termProgram"].string {
        case "iTerm.app": return "com.googlecode.iterm2"
        case "Apple_Terminal": return "com.apple.Terminal"
        case "vscode": return "com.microsoft.VSCode"
        case "ghostty": return "com.mitchellh.ghostty"
        case "WarpTerminal": return "dev.warp.Warp-Stable"
        case "WezTerm": return "com.github.wez.wezterm"
        default: break
        }
        if host["entrypoint"] == "claude-vscode" { return "com.microsoft.VSCode" }
        return nil
    }
}

extension Request {
    /// The app this session runs in, to bring forward for "Answer in Claude".
    public var hostBundleID: String? { SessionHost.bundleID(for: host) }
}
