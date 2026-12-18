import AppKit
import Foundation
import SwiftUI
import Testing
import YaapCore

/// Renders real cards to PNG files, for looking at the layout without
/// sending requests by hand. Off unless asked for:
///
///   TEST_RUNNER_YAAP_SNAPSHOTS=/some/folder xcodebuild … test
///
/// (xcodebuild passes TEST_RUNNER_-prefixed variables to the tests.)
@MainActor
@Suite("Card snapshots", .serialized, .enabled(if: ProcessInfo.processInfo.environment["YAAP_SNAPSHOTS"] != nil))
struct SnapshotTests {
    /// The kinds recorded from Claude Code on Nov 29 (protocol/fixtures/).
    static let recorded: [(name: String, kind: String, hook: JSON)] = [
        ("plan", "permission", try! fixture("permission-request.exit-plan-mode.json")),
        ("search", "permission", try! fixture("permission-request.web-search.json")),
        ("read", "permission", try! fixture("permission-request.read.json")),
        ("notebook", "permission", try! fixture("permission-request.notebook-edit.json")),
    ]

    static var samples: [(name: String, kind: String, hook: JSON)] { written + recorded }

    static let written: [(name: String, kind: String, hook: JSON)] = [
        ("bash", "permission", [
            "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
            "tool_input": [
                "command": "git log --oneline -20 | grep -i panel && find . -name \"*.swift\" -newer project.yml -print0 | xargs -0 wc -l",
                "description": "List recent panel commits and count lines in changed Swift files",
            ],
            "permission_suggestions": [
                ["type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "git log --oneline -20"]],
                 "behavior": "allow", "destination": "localSettings"],
            ],
        ]),
        ("edit", "permission", [
            "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Edit",
            "tool_input": ["file_path": "/Users/you/demo/Sources/Greeting.swift",
                           "old_string": "let greeting = \"Hello\"\nprint(greeting)",
                           "new_string": "let greeting = \"Hello, Yaap\"\nprint(greeting)\nprint(\"Bye\")"],
        ]),
        ("write", "permission", [
            "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "Write",
            "tool_input": ["file_path": "/Users/you/demo/NOTES.md", "content": "# Notes\n\nOne\nTwo\n"],
        ]),
        ("fetch", "permission", [
            "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "WebFetch",
            "tool_input": ["url": "https://example.com/docs/getting-started", "prompt": "Summarise"],
            "permission_suggestions": [
                ["type": "addRules", "rules": [["toolName": "WebFetch", "ruleContent": "domain:example.com"]],
                 "behavior": "allow", "destination": "userSettings"],
            ],
        ]),
        ("mcp", "permission", [
            "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest",
            "tool_name": "mcp__github__create_issue",
            "tool_input": ["owner": "you", "repo": "demo", "title": "The panel is great", "labels": ["feedback"]],
        ]),
        ("question", "question", [
            "session_id": "s1", "cwd": "/Users/you/notes", "hook_event_name": "PermissionRequest", "tool_name": "AskUserQuestion",
            "tool_input": ["questions": [
                ["question": "Where should the notes app keep its data?", "header": "Storage", "multiSelect": false,
                 "options": [["label": "SQLite", "description": "One file, nothing to run"],
                             ["label": "Postgres", "description": "A server, for many users"],
                             ["label": "Plain files", "description": "Markdown in a folder"]]],
                ["question": "Which devices should it sync to?", "header": "Sync", "multiSelect": true,
                 "options": [["label": "Mac", "description": ""], ["label": "iPhone", "description": "Needs the iOS app"],
                             ["label": "Web", "description": ""]]],
                ["question": "What should we call it?", "header": "Name", "multiSelect": false,
                 "options": [["label": "Notes", "description": ""], ["label": "Jot", "description": ""], ["label": "Margin", "description": ""]]],
            ]],
        ]),
    ]

    @Test(arguments: Array(0..<10))
    func snapshot(_ index: Int) async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["YAAP_SNAPSHOTS"])
        let sample = Self.samples[index]
        let h = try Harness()
        defer { h.stop() }
        let client = try RawClient(socket: h.socket)
        defer { client.close() }
        // As the bridge sends it from the Desktop app, with the session's title.
        client.send(requestLine(id: sample.name, kind: sample.kind, hook: sample.hook, sentAt: nowMs(),
                                host: ["app": "Claude", "entrypoint": "claude-desktop"], sessionTitle: "Fix the panel's queue"))
        // A second card, so "+1 waiting" shows.
        let second = try RawClient(socket: h.socket)
        defer { second.close() }
        second.send(requestLine(id: "second", hook: Self.samples[0].hook, sentAt: nowMs()))
        try await h.waitForCards(2)

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            // The card draws its own surface; a backdrop like a desktop shows
            // its edges and the card waiting behind it.
            let backdrop = appearance == .aqua ? Color(hex: 0xE2E1DE) : Color(hex: 0x0E0E0D)
            let state = PanelState()
            let hosting = NSHostingView(rootView: PanelView(store: h.store, state: state, onHide: {}).padding(16).background(backdrop))
            hosting.appearance = NSAppearance(named: appearance)
            let size = hosting.intrinsicContentSize
            let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = hosting
            window.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(600)) // past the 0 s arming and one render
            let suffix = appearance == .aqua ? "light" : "dark"
            try save(hosting, to: folder, as: "\(sample.name)-\(suffix)")
            if sample.name == "bash" {
                // ⌘ held: the buttons show their keys.
                state.isKey = true
                state.showsKeys = true
                try await Task.sleep(for: .milliseconds(100))
                try save(hosting, to: folder, as: "\(sample.name)-keys-\(suffix)")
                state.isKey = false
                state.showsKeys = false
                // Tucked into the right edge: only the tab, at the left.
                state.tucked = .right
                try await Task.sleep(for: .milliseconds(400))
                try save(hosting, to: folder, as: "\(sample.name)-tucked-\(suffix)")
                state.tucked = nil
            }
            if sample.kind == "question" {
                // The panel has focus: number keys show. 1 picks the first
                // option and, a single choice, moves on at once. ⌘ is held.
                state.isKey = true
                state.showsKeys = true
                state.press(.number(1))
                try await Task.sleep(for: .milliseconds(300))
                try save(hosting, to: folder, as: "\(sample.name)-step2-\(suffix)")
            }
            window.orderOut(nil)
        }
    }

    /// The view as a PNG at 2x, like a Retina screen: the window is off
    /// screen, so it would otherwise render at 1x.
    private func save(_ hosting: NSView, to folder: String, as name: String) throws {
        hosting.layoutSubtreeIfNeeded()
        let scale: CGFloat = 2
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(hosting.bounds.width * scale),
            pixelsHigh: Int(hosting.bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = hosting.bounds.size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let png = try #require(rep.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }
}
