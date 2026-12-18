import AppKit
import Foundation
import Testing
import YaapCore

/// design/README.md, Accessibility: VoiceOver hears each card once it's on
/// screen, the panel can take the keys by hand, and Increase Contrast
/// strengthens hairlines. (SwiftUI builds its accessibility tree only for a
/// real accessibility client, so the card's labels are checked on the
/// installed app instead; see macos/README.md.)
/// The "app in front" is a stand-in; the panel shows for a moment.
@MainActor
@Suite("Accessibility", .serialized)
struct AccessibilityTests {
    let hook: JSON = [
        "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
        "tool_input": ["command": "touch a.txt", "description": "Create a.txt"],
    ]
    let iTerm: [String: String] = ["CLAUDE_CODE_ENTRYPOINT": "cli", "TERM_PROGRAM": "iTerm.app"]

    final class Front {
        var app: String?
        init(_ app: String?) { self.app = app }
    }

    @Test("VoiceOver hears each card once, when it's on screen")
    func announcements() async throws {
        let h = try Harness()
        defer { h.stop() }
        let front = Front("com.googlecode.iterm2")
        var heard: [String] = []
        let controller = PanelController(store: h.store, frontmostApp: { front.app }, showEverywhere: { false })
        controller.announce = { heard.append($0) }
        h.store.onChange = { controller.update() }
        defer { controller.hide() }

        // It waits in iTerm, the app that asked: nothing is said yet.
        let first = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        #expect(controller.isWaitingForAskingApp)
        #expect(heard.isEmpty)

        // You switch away: it shows, and is said once.
        front.app = "com.apple.Safari"
        controller.frontmostAppChanged()
        #expect(controller.isVisible)
        #expect(heard == ["Permission request from demo, in iTerm: Bash command, create a.txt. touch a.txt"])
        controller.update()
        #expect(heard.count == 1, "the same card isn't said again")

        // A second card joins the queue behind it: not said until it's in front.
        var second = hook
        second = ["session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
                  "tool_input": ["command": "touch b.txt"]]
        let next = try h.bridge("permission", second, env: iTerm)
        try await h.waitForCards(2)
        #expect(heard.count == 1)
        #expect(h.store.decide(try #require(h.store.front).id, .deny()))
        #expect(heard.count == 2)
        #expect(heard.last == "Permission request from demo, in iTerm: Bash command. touch b.txt")

        h.store.passAll()
        _ = try await first.result()
        _ = try await next.result()
    }

    @Test("Show panel takes the keys, so the keyboard alone can answer")
    func showPanelTakesTheKeys() async throws {
        let h = try Harness()
        defer { h.stop() }
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        let controller = PanelController(store: h.store, frontmostApp: { "com.googlecode.iterm2" }, showEverywhere: { false })
        var heard: [String] = []
        controller.announce = { heard.append($0) }
        defer { controller.hide() }
        controller.update()
        #expect(!controller.isVisible)
        #expect(heard.isEmpty)

        controller.showByHand()
        #expect(controller.isVisible)
        #expect(controller.window?.isKeyWindow == true)
        #expect(heard.count == 1, "shown by hand, it's said too")
        h.store.passAll()
    }

    @Test("Increase Contrast turns hairlines into lineStrong")
    func contrast() {
        let strong = (light: NSColor(hex: 0xD9D8D4), dark: NSColor(hex: 0x3B3A37))
        for shade in [Theme.lineShade, Theme.hairlineShade, Theme.edgeShade] {
            #expect(shade.resolved(for: .accessibilityHighContrastAqua) == strong.light)
            #expect(shade.resolved(for: .accessibilityHighContrastDarkAqua) == strong.dark)
        }
        // Without it, the usual hairlines.
        #expect(Theme.lineShade.resolved(for: .aqua) == NSColor(hex: 0xECEBE8))
        #expect(Theme.lineShade.resolved(for: .darkAqua) == NSColor(hex: 0x2A2A28))
        #expect(Theme.edgeShade.resolved(for: .aqua) == NSColor(hex: 0x1A1A19, alpha: 0.14))
    }
}
