import AppKit
import Foundation
import SwiftUI
import Testing
import YaapCore

/// Mouse clicks on the real panel: a click on a button reaches it, and what
/// it sends reaches Claude. The panel shows on screen for a moment while
/// these run. The clicks go straight to the window, so they can't catch a
/// window-server drag region taking them first: that needs a real mouse.
@MainActor
@Suite("Clicks on the panel", .serialized)
struct PanelClickTests {
    let hook: JSON = [
        "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
        "tool_input": ["command": "touch a.txt", "description": "Create a.txt"],
    ]

    @Test("clicking Allow allows", arguments: ["Allow", "Deny", "Answer in Claude"])
    func clickAButton(_ title: String) async throws {
        let h = try Harness(armDelay: 0.4)
        defer { h.stop() }
        // From a terminal Yaap can't name: "Answer in Claude" then has no
        // app to bring forward while the tests run.
        let run = try h.bridge("permission", hook, env: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        try await h.waitForCards(1)
        let controller = PanelController(store: h.store, frontmostApp: { nil }) // not the app that asked
        h.store.onChange = { controller.update() }
        controller.update()
        defer { controller.hide() }
        try await Task.sleep(for: .milliseconds(600)) // laid out and armed

        let panel = try #require(controller.window)
        click(Self.buttons[title]!, in: panel)

        let result = try await run.result(timeout: .seconds(5))
        switch title {
        case "Allow": #expect(result.json?["hookSpecificOutput"]["decision"]["behavior"] == "allow")
        case "Deny": #expect(result.json?["hookSpecificOutput"]["decision"]["behavior"] == "deny")
        default: #expect(result.stdout == "")
        }
        #expect(h.store.cards.isEmpty)
    }

    @Test("a click before the buttons are armed does nothing")
    func tooSoon() async throws {
        let h = try Harness(armDelay: 2)
        defer { h.stop() }
        let run = try h.bridge("permission", hook)
        try await h.waitForCards(1)
        let controller = PanelController(store: h.store, frontmostApp: { nil }) // not the app that asked
        controller.update()
        defer { controller.hide() }
        try await Task.sleep(for: .milliseconds(300))
        let panel = try #require(controller.window)
        click(Self.buttons["Allow"]!, in: panel)
        try await Task.sleep(for: .milliseconds(300))
        #expect(h.store.cards.count == 1)
        #expect(!run.isFinished)
    }

    /// Where the footer's buttons are, in window points from the bottom-left
    /// corner (12 pt footer padding, 30 pt buttons, Allow 104 pt wide at the
    /// right), measured on the snapshots. SwiftUI doesn't build its
    /// accessibility tree in-process, so the buttons can't be looked up by
    /// name.
    static let buttons: [String: NSPoint] = [
        "Allow": NSPoint(x: 348, y: 27),
        "Deny": NSPoint(x: 252, y: 27),
        "Answer in Claude": NSPoint(x: 74, y: 27),
    ]

    /// A left click, delivered to the window the way AppKit delivers a real one.
    private func click(_ point: NSPoint, in window: NSWindow) {
        for (type, pressure) in [(NSEvent.EventType.leftMouseDown, Float(1)), (.leftMouseUp, 0)] {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: pressure
            )!
            window.sendEvent(event)
        }
    }
}
