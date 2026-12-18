import AppKit
import Foundation
import Testing

/// Renders the settings window to PNG files, light and dark. Off unless
/// asked for, like the other snapshots:
///
///   TEST_RUNNER_YAAP_SNAPSHOTS=/some/folder xcodebuild … test
///
/// It only reads the settings (the test app shares Yaap's), never changes
/// them.
@MainActor
@Suite("Settings snapshots", .serialized, .enabled(if: ProcessInfo.processInfo.environment["YAAP_SNAPSHOTS"] != nil))
struct SettingsSnapshotTests {
    @Test func snapshot() async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["YAAP_SNAPSHOTS"])
        let model = SettingsModel(loginItem: LoginItem())
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let window = SettingsWindowController.makeWindow(model: model)
            window.appearance = NSAppearance(named: appearance)
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            window.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(700))
            let image = try #require(WelcomeSnapshotTests.capture(window))
            window.orderOut(nil)
            let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            let suffix = appearance == .aqua ? "light" : "dark"
            try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("settings-\(suffix).png"))
        }
    }
}
