import AppKit
import Foundation
import Testing
import YaapCore

/// When the panel shows (design/README.md): it waits while the app that
/// asked is in front, shows when you switch away, and its buttons wait 0.4 s
/// again whenever it comes into view. The "app in front" is a stand-in, so
/// nothing here depends on what's on your screen; the panel does show for a
/// moment while these run.
@MainActor
@Suite("When the panel shows", .serialized)
struct PanelShowsTests {
    let hook: JSON = [
        "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
        "tool_input": ["command": "touch a.txt", "description": "Create a.txt"],
    ]
    /// A request from a session in iTerm.
    let iTerm: [String: String] = ["CLAUDE_CODE_ENTRYPOINT": "cli", "TERM_PROGRAM": "iTerm.app"]

    final class Front {
        var app: String?
        init(_ app: String?) { self.app = app }
    }

    @Test("it waits while the app that asked is in front, shows when you leave, and its buttons wait again")
    func waitsThenShows() async throws {
        let h = try Harness(armDelay: 0.4)
        defer { h.stop() }
        let front = Front("com.googlecode.iterm2")
        let run = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        let controller = PanelController(store: h.store, frontmostApp: { front.app }, showEverywhere: { false })
        h.store.onChange = { controller.update() }
        controller.update()
        defer { controller.hide() }

        #expect(controller.isWaitingForAskingApp)
        #expect(!controller.isVisible)
        try await Task.sleep(for: .milliseconds(500))
        #expect(h.store.isFrontArmed, "armed while it waited, out of sight")

        // You switch to another app: the panel shows, and its buttons wait again.
        front.app = "com.apple.Safari"
        let switched = Date()
        controller.frontmostAppChanged()
        #expect(controller.isVisible)
        #expect(!controller.isWaitingForAskingApp)
        #expect(h.store.frontSince >= switched, "re-armed as it came into view")

        // Back to iTerm: hidden again; the card keeps its place.
        front.app = "com.googlecode.iterm2"
        controller.frontmostAppChanged()
        #expect(controller.isWaitingForAskingApp)
        #expect(!controller.isVisible)
        #expect(h.store.cards.count == 1)

        h.store.passAll()
        #expect(try await run.result().stdout == "")
    }

    @Test("the setting shows it everywhere, and an app Yaap can't name never holds it back")
    func settingAndUnknownApps() async throws {
        let h = try Harness()
        defer { h.stop() }
        let front = Front("com.googlecode.iterm2")
        let everywhere = Front(nil) // nil: off
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        let controller = PanelController(store: h.store, frontmostApp: { front.app }, showEverywhere: { everywhere.app != nil })
        defer { controller.hide() }
        controller.update()
        #expect(controller.isWaitingForAskingApp)

        everywhere.app = "on"
        controller.update()
        #expect(controller.isVisible)
        h.store.passAll()

        // A terminal Yaap can't name (no clues): the panel shows.
        everywhere.app = nil
        _ = try h.bridge("permission", hook, env: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        try await h.waitForCards(1)
        controller.update()
        #expect(!controller.isWaitingForAskingApp)
        #expect(controller.isVisible)
        h.store.passAll()
    }

    @Test("the sound: when a card arrives and shows, not while it waits, not for a queue on screen, at most every 2 s")
    func sound() async throws {
        let h = try Harness()
        defer { h.stop() }
        let front = Front("com.apple.Safari")
        let controller = PanelController(store: h.store, frontmostApp: { front.app }, showEverywhere: { false }, sound: { "Tink" })
        var played: [String] = []
        controller.playSound = { played.append($0) }
        h.store.onChange = { controller.update() }
        defer { controller.hide() }

        // A card arrives while you're in another app: the panel shows, one sound.
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        #expect(controller.isVisible)
        #expect(played == ["Tink"])

        // Another joins the queue already on screen: no sound.
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(2)
        #expect(played.count == 1)
        h.store.passAll()

        // While you're in the app that asked, the card waits: no sound, and
        // none when it shows later because you switched away.
        front.app = "com.googlecode.iterm2"
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        #expect(controller.isWaitingForAskingApp)
        front.app = "com.apple.Safari"
        controller.frontmostAppChanged()
        #expect(controller.isVisible)
        #expect(played.count == 1)
        h.store.passAll()
    }

    @Test("no sound when none is picked")
    func silence() async throws {
        let h = try Harness()
        defer { h.stop() }
        let controller = PanelController(store: h.store, frontmostApp: { nil }, showEverywhere: { false }, sound: { nil })
        var played = 0
        controller.playSound = { _ in played += 1 }
        h.store.onChange = { controller.update() }
        defer { controller.hide() }
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        #expect(controller.isVisible)
        #expect(played == 0)
        h.store.passAll()
    }

    @Test("a card arriving after the queue emptied shows at its full height")
    func fullHeightAfterEmpty() async throws {
        let h = try Harness()
        defer { h.stop() }
        let controller = PanelController(store: h.store, frontmostApp: { "com.apple.Safari" }, showEverywhere: { false })
        h.store.onChange = { controller.update() }
        defer { controller.hide() }

        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        try await Task.sleep(for: .milliseconds(500))
        let panel = try #require(controller.window)
        let full = panel.frame.height
        h.store.passAll()
        try await waitUntil("faded out", timeout: .seconds(1)) { !panel.isVisible }

        // You're in another app: it shows as it arrives, not too short.
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        try await Task.sleep(for: .milliseconds(500))
        #expect(panel.isVisible)
        #expect(abs(panel.frame.height - full) < 1, "\(panel.frame.height) vs \(full)")
        let content = try #require(panel.contentView?.subviews.first).intrinsicContentSize.height
        #expect(abs(panel.frame.height - content) < 1, "\(panel.frame.height) vs content \(content)")
        h.store.passAll()
    }

    @Test("Show panel in the menu shows it anyway, until you switch apps")
    func byHand() async throws {
        let h = try Harness()
        defer { h.stop() }
        let front = Front("com.googlecode.iterm2")
        _ = try h.bridge("permission", hook, env: iTerm)
        try await h.waitForCards(1)
        let controller = PanelController(store: h.store, frontmostApp: { front.app }, showEverywhere: { false })
        defer { controller.hide() }
        controller.update()
        #expect(!controller.isVisible)

        controller.showByHand()
        #expect(controller.isVisible)
        controller.update() // a new event changes nothing
        #expect(controller.isVisible)

        controller.frontmostAppChanged() // still iTerm, but you switched: the rule is back
        #expect(!controller.isVisible)
        h.store.passAll()
    }
}
