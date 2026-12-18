import AppKit
import YaapCore

/// The app a session runs in: its icon for the card, and bringing it forward
/// when you choose "Answer in Claude".
@MainActor
enum HostApp {
    private static var icons: [String: NSImage] = [:]

    /// Opens the session's app (Claude, iTerm, VS Code…) so you can answer
    /// there. Does nothing if the request doesn't say which app it is.
    static func bringForward(_ request: Request) {
        guard let id = request.hostBundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration, completionHandler: nil)
    }

    static func icon(for request: Request) -> NSImage? {
        guard let id = request.hostBundleID else { return nil }
        if let icon = icons[id] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons[id] = icon
        return icon
    }
}
