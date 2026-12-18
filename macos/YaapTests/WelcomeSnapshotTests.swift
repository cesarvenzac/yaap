import AppKit
import Foundation
import ServiceManagement
import SwiftUI
import Testing

/// Renders the welcome window in a few states to PNG files, light and dark.
/// Off unless asked for, like the card snapshots:
///
///   TEST_RUNNER_YAAP_SNAPSHOTS=/some/folder xcodebuild … test
@MainActor
@Suite("Welcome snapshots", .serialized, .enabled(if: ProcessInfo.processInfo.environment["YAAP_SNAPSHOTS"] != nil))
struct WelcomeSnapshotTests {
    enum Sample: String, CaseIterable {
        /// First launch: claude found, plugin not installed.
        case fresh
        /// After "Run them for me" and a test request.
        case done
        /// No claude command anywhere.
        case missing
    }

    @Test(arguments: Sample.allCases)
    func snapshot(_ sample: Sample) async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["YAAP_SNAPSHOTS"])
        let model = WelcomeModel(loginItem: LoginItem(service: StillLoginService(on: sample == .done)), bridge: bridgePath())
        // The test runner's icon is a folder; show Yaap's, from the app the scheme built.
        let app = URL(fileURLWithPath: bridgePath()).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        NSApplication.shared.applicationIconImage = NSWorkspace.shared.icon(forFile: app.path)
        let cli = ClaudeCLI(path: YaapPaths.home + "/.local/bin/claude", onPath: true, searchPath: "/usr/bin:/bin")
        switch sample {
        case .fresh:
            model.cli = .found(cli, version: "2.1.332 (Claude Code)")
            model.plugin = .notInstalled
        case .done:
            model.cli = .found(cli, version: "2.1.332 (Claude Code)")
            model.plugin = .installed
            model.run = .succeeded
            model.ran = [
                .init(id: 0, command: Onboarding.display(Onboarding.pluginCommands[0]),
                      output: "Adding marketplace…\nCloning repository: https://github.com/cesarvenzac/yaap.git\n✔ Successfully added marketplace: yaap", status: 0),
                .init(id: 1, command: Onboarding.display(Onboarding.pluginCommands[1]),
                      output: "Installing plugin \"yaap@yaap\"...✔ Successfully installed plugin: yaap@yaap (scope: user)", status: 0),
            ]
            model.test = .done(.allowed)
        case .missing:
            model.cli = .missing
            model.plugin = .unknown
        }

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let window = WelcomeWindowController.makeWindow(model: model, onDone: {})
            window.appearance = NSAppearance(named: appearance)
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            window.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(700)) // layout, the height, one render
            let image = try #require(Self.capture(window))
            window.orderOut(nil)
            let rep = NSBitmapImageRep(cgImage: image)
            let png = try #require(rep.representation(using: .png, properties: [:]))
            let suffix = appearance == .aqua ? "light" : "dark"
            try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("welcome-\(sample.rawValue)-\(suffix).png"))
        }
    }

    /// The window as the window server draws it: title bar, materials and
    /// switches included. A process may always capture its own windows.
    /// `CGWindowListCreateImage` is hidden from Swift on macOS 15 and later,
    /// so it is looked up at run time; `cacheDisplay` is the fallback.
    static func capture(_ window: NSWindow) -> CGImage? {
        typealias CreateImage = @convention(c) (CGRect, UInt32, CGWindowID, UInt32) -> Unmanaged<CGImage>?
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") { // RTLD_DEFAULT
            let create = unsafeBitCast(symbol, to: CreateImage.self)
            let includingWindow: UInt32 = 1 << 3, boundsIgnoreFraming: UInt32 = 1 << 0, bestResolution: UInt32 = 1 << 3
            if let image = create(.null, includingWindow, CGWindowID(window.windowNumber), boundsIgnoreFraming | bestResolution)?
                .takeRetainedValue(), image.width > 1
            {
                return image
            }
        }
        guard let view = window.contentView?.superview,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.cgImage
    }
}

/// Launch at login, fixed on or off.
@MainActor
private struct StillLoginService: LoginService {
    let on: Bool
    var status: SMAppService.Status { on ? .enabled : .notRegistered }
    func register() throws {}
    func unregister() throws {}
    func openSettings() {}
}
