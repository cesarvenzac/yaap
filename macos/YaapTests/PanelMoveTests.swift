import AppKit
import Foundation
import Testing
import YaapCore

/// Throwing and tucking the real panel, and the ⌘ key chips
/// (design/README.md, "Where the panel sits" and Keys). The panel shows on
/// screen for a moment while these run. Where it lands depends on this Mac's
/// screens, so they check it lands where PanelPlacement says. The drag
/// itself needs a real mouse.
@MainActor
@Suite("Moving the panel", .serialized)
struct PanelMoveTests {
    let hook: JSON = [
        "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
        "tool_input": ["command": "touch a.txt", "description": "Create a.txt"],
    ]

    /// The tests' own corner and screen, never Yaap's.
    static let defaults: UserDefaults = {
        let name = "io.github.cesarvenzac.YaapTests.panel"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }()

    /// A card on screen, in the top-right corner.
    func showing(_ h: Harness) async throws -> (PanelController, NSWindow) {
        Self.defaults.removeObject(forKey: PanelController.cornerKey)
        Self.defaults.removeObject(forKey: PanelController.screenKey)
        let controller = PanelController(store: h.store, frontmostApp: { nil }, showEverywhere: { false }, sound: { nil }, defaults: Self.defaults)
        h.store.onChange = { controller.update() }
        _ = try h.bridge("permission", hook, env: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        try await h.waitForCards(1)
        try await Task.sleep(for: .milliseconds(400))
        let panel = try #require(controller.window)
        #expect(panel.isVisible)
        return (controller, panel)
    }

    func near(_ a: NSRect, _ b: NSRect) -> Bool {
        abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 && abs(a.width - b.width) < 1 && abs(a.height - b.height) < 1
    }

    @Test("let go, it flies to the corner it was heading for, and remembers it")
    func throwsToACorner() async throws {
        let h = try Harness()
        defer { h.stop() }
        let (controller, panel) = try await showing(h)
        defer { controller.hide() }
        let visible = try #require(panel.screen).visibleFrame
        #expect(near(panel.frame, PanelPlacement.frame(size: panel.frame.size, corner: .topRight, in: visible)))

        // Thrown from the top right so it would come to rest near the bottom
        // left of the same screen.
        let rest = CGPoint(x: visible.minX + 300, y: visible.minY + 200)
        let velocity = CGVector(dx: (rest.x - panel.frame.midX) / PanelPlacement.carry, dy: (rest.y - panel.frame.midY) / PanelPlacement.carry)
        var changed: PanelCorner?
        controller.onCornerChange = { changed = $0 }
        controller.release(velocity: velocity)
        try await waitUntil("landed", timeout: .seconds(2)) {
            near(panel.frame, PanelPlacement.frame(size: panel.frame.size, corner: .bottomLeft, in: visible))
        }
        #expect(controller.corner == .bottomLeft)
        #expect(changed == .bottomLeft)
        #expect(Self.defaults.string(forKey: PanelController.cornerKey) == "bottomLeft")
        h.store.passAll()
    }

    @Test("tucked, only the tab shows; new cards leave it tucked; brought back, its buttons wait again")
    func tucks() async throws {
        let h = try Harness(armDelay: 0.4)
        defer { h.stop() }
        let (controller, panel) = try await showing(h)
        defer { controller.hide() }
        let screen = try #require(panel.screen)
        let visible = screen.visibleFrame

        controller.tuck(.right, on: screen, centerY: visible.midY)
        #expect(controller.tuckedEdge == .right)
        try await waitUntil("tucked", timeout: .seconds(2)) { abs(panel.frame.minX - (visible.maxX - PanelPlacement.tabWidth)) < 1 }
        #expect(abs(panel.frame.midY - visible.midY) < 1)

        // Another card: the tab counts it, and the panel stays tucked.
        _ = try h.bridge("permission", hook, env: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        try await h.waitForCards(2)
        #expect(controller.tuckedEdge == .right)

        let back = Date()
        controller.untuck()
        #expect(controller.tuckedEdge == nil)
        #expect(h.store.frontSince >= back, "re-armed as it came back")
        // At its height now: the second card's edge may still be joining.
        try await waitUntil("back in its corner", timeout: .seconds(2)) {
            near(panel.frame, PanelPlacement.frame(size: panel.frame.size, corner: .topRight, in: visible))
        }

        // Tucked again, then the queue empties: it next appears in its corner.
        controller.tuck(.left, on: screen, centerY: visible.midY)
        h.store.passAll()
        try await waitUntil("faded out", timeout: .seconds(1)) { !panel.isVisible }
        #expect(controller.tuckedEdge == nil)
    }

    @Test("holding ⌘ alone shows the keys after a moment; anything else hides them")
    func commandShowsKeys() async throws {
        let h = try Harness()
        defer { h.stop() }
        let (controller, panel) = try await showing(h)
        defer { controller.hide() }
        func flags(_ modifiers: NSEvent.ModifierFlags) throws {
            let event = try #require(NSEvent.keyEvent(
                with: .flagsChanged, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: 55))
            panel.sendEvent(event)
        }

        try flags(.command)
        #expect(!controller.showsKeys, "not at once: ⌘ is also for shortcuts")
        try await Task.sleep(for: .milliseconds(450))
        #expect(controller.showsKeys)
        try flags([])
        #expect(!controller.showsKeys)

        // ⌘⇧ is a shortcut on its way, not a look at the keys.
        try flags([.command, .shift])
        try await Task.sleep(for: .milliseconds(450))
        #expect(!controller.showsKeys)
        // Let go of ⌘ before the moment is up: nothing shows.
        try flags(.command)
        try await Task.sleep(for: .milliseconds(100))
        try flags([])
        try await Task.sleep(for: .milliseconds(400))
        #expect(!controller.showsKeys)
        h.store.passAll()
    }
}
