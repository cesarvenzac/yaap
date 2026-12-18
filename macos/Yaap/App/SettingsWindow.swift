import AppKit
import SwiftUI
import YaapCore

/// Yaap's settings, saved as they change. The app reacts through the
/// callbacks: the panel moves, shows or hides.
@MainActor
@Observable
final class SettingsModel {
    let loginItem: LoginItem

    /// The corner the panel sits in: from here, or a drag.
    var corner: PanelCorner {
        didSet {
            UserDefaults.standard.set(corner.rawValue, forKey: PanelController.cornerKey)
            if corner != oldValue { onCorner?(corner) }
        }
    }

    /// The sound when a request shows up ("" when off, the default). Picking
    /// one plays it once.
    var sound: String {
        didSet {
            UserDefaults.standard.set(sound, forKey: PanelSound.key)
            if !sound.isEmpty, sound != oldValue { PanelSound.play(sound) }
        }
    }

    /// "Show even in the app that asked": off, the panel waits while you're
    /// in the app that asked (design/README.md, "When the panel shows").
    var showEverywhere: Bool {
        didSet {
            UserDefaults.standard.set(showEverywhere, forKey: PanelController.showEverywhereKey)
            onShowEverywhere?()
        }
    }

    /// "Focus the panel with ⌃⌥Y": on by default (design/README.md, "Keys").
    var focusShortcut: Bool {
        didSet {
            UserDefaults.standard.set(focusShortcut, forKey: Self.focusShortcutKey)
            onFocusShortcut?()
        }
    }
    static let focusShortcutKey = "focusShortcut"

    /// "Check for updates automatically", when this build updates itself
    /// (design/README.md, "Updates"). Sparkle keeps the answer; the app
    /// reads it in through `updates` and refreshes it when the window opens.
    var checksForUpdates = false {
        didSet { if checksForUpdates != oldValue { updates?.set(checksForUpdates) } }
    }
    /// Nil for a build without updates: the setting doesn't show.
    @ObservationIgnored var updates: (get: () -> Bool, set: (Bool) -> Void)? {
        didSet { hasUpdates = updates != nil; refreshUpdates() }
    }
    private(set) var hasUpdates = false

    /// Sparkle's own window may have changed it since.
    func refreshUpdates() {
        if let updates { checksForUpdates = updates.get() }
    }

    @ObservationIgnored var onCorner: ((PanelCorner) -> Void)?
    @ObservationIgnored var onShowEverywhere: (() -> Void)?
    @ObservationIgnored var onFocusShortcut: (() -> Void)?

    init(loginItem: LoginItem) {
        self.loginItem = loginItem
        let defaults = UserDefaults.standard
        corner = PanelCorner(rawValue: defaults.string(forKey: PanelController.cornerKey) ?? "") ?? .standard
        sound = defaults.string(forKey: PanelSound.key) ?? ""
        showEverywhere = defaults.bool(forKey: PanelController.showEverywhereKey)
        focusShortcut = defaults.object(forKey: Self.focusShortcutKey) as? Bool ?? true
    }
}

/// Yaap's settings: where the panel appears, the sound, and the two
/// toggles the menu has too (design/README.md, "Settings"). Changes apply at
/// once; there is no Save button.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let model: SettingsModel
    private var window: NSWindow?
    /// The app you were in, to go back to when the window closes.
    private var previousApp: NSRunningApplication?

    init(model: SettingsModel) {
        self.model = model
    }

    func show() {
        model.refreshUpdates()
        let window = self.window ?? makeWindow()
        if !window.isVisible { window.center() }
        model.loginItem.refresh()
        if let front = NSWorkspace.shared.frontmostApplication, front != .current {
            previousApp = front
        }
        // A menu-bar app isn't active by itself; a window you asked for is.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        model.loginItem.refresh()
    }

    /// Back to the app you were in, unless you've moved on already.
    func windowWillClose(_ notification: Notification) {
        defer { previousApp = nil }
        guard NSApp.isActive, let previousApp, !previousApp.isTerminated else { return }
        previousApp.activate()
    }

    private func makeWindow() -> NSWindow {
        let window = Self.makeWindow(model: model)
        window.delegate = self
        self.window = window
        return window
    }

    /// The window itself (the snapshot tests make one too).
    static func makeWindow(model: SettingsModel) -> NSWindow {
        let hosting = NSHostingController(rootView: SettingsView(model: model))
        hosting.sizingOptions = [.preferredContentSize]
        let window = SettingsNSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.title = "Yaap Settings"
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        return window
    }
}

/// Escape and ⌘W close it: a menu-bar app has no menu bar to hold ⌘W.
private final class SettingsNSWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// Quiet system sounds to pick from (design/README.md, "Sound").
enum PanelSound {
    static let key = "sound"
    static let choices = ["Tink", "Pop", "Glass", "Purr"]

    /// The sound picked, or nil when it's off (the default).
    static var current: String? {
        let name = UserDefaults.standard.string(forKey: key) ?? ""
        return name.isEmpty ? nil : name
    }

    static func play(_ name: String) {
        NSSound(named: NSSound.Name(name))?.play()
    }
}

struct SettingsView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSection(title: "Where the panel appears") {
                HStack(alignment: .center, spacing: 18) {
                    CornerPicker(corner: $model.corner)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: model.corner.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        Text("Throw the panel toward a corner to move it there too.")
                            .font(Theme.label)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Rule()
            SettingsSection(title: nil) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Caption(title: "Sound", detail: "A soft sound when a request shows up.")
                    Picker("Sound", selection: $model.sound) {
                        Text("Off").tag("")
                        ForEach(PanelSound.choices, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            Rule()
            SettingsSection(title: nil) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $model.showEverywhere) {
                        Caption(title: "Show even in the app that asked",
                                detail: "Otherwise the panel waits while Claude's own prompt is in front of you.")
                    }
                    Toggle(isOn: $model.focusShortcut) {
                        Caption(title: "Focus the panel with ⌃⌥Y",
                                detail: "From any app: the panel shows and takes the keys.")
                    }
                    Toggle(isOn: Binding(get: { model.loginItem.isOn }, set: { model.loginItem.set($0) })) {
                        Caption(title: "Launch Yaap at login", detail: loginDetail)
                    }
                    if model.hasUpdates {
                        Toggle(isOn: $model.checksForUpdates) {
                            Caption(title: "Check for updates automatically",
                                    detail: "Asks GitHub for a newer Yaap, about once a day. Nothing about you is sent.")
                        }
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Theme.accent)
            }
        }
        .frame(width: 420)
        .background(Theme.surface)
    }

    private var loginDetail: String? {
        if let error = model.loginItem.error { return "Couldn't change it: \(error)" }
        if model.loginItem.state == .needsApproval { return "Allow Yaap in System Settings › General › Login Items." }
        return nil
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(verbatim: title).font(Theme.kind).foregroundStyle(Theme.muted)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
}

private struct Rule: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }
}

/// A setting's name, and a line on what it does.
private struct Caption: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(Theme.body).foregroundStyle(Theme.ink)
            if let detail {
                Text(verbatim: detail)
                    .font(Theme.label)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A small drawing of a screen with a button in each corner; the current
/// corner is filled in Yaap blue.
private struct CornerPicker: View {
    @Binding var corner: PanelCorner

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(Theme.strip)
            VStack(spacing: 0) {
                Rectangle().fill(Theme.line).frame(height: 7) // the menu bar
                Spacer()
            }
            .clipShape(shape)
            shape.strokeBorder(Theme.lineStrong, lineWidth: 1)
            VStack {
                HStack { button(.topLeft); Spacer(); button(.topRight) }
                Spacer()
                HStack { button(.bottomLeft); Spacer(); button(.bottomRight) }
            }
            .padding(.horizontal, 8)
            .padding(.top, 13)
            .padding(.bottom, 8)
        }
        .frame(width: 168, height: 104)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Where the panel appears")
    }

    private func button(_ option: PanelCorner) -> some View {
        CornerButton(selected: corner == option) { corner = option }
            .accessibilityLabel(option.name)
            .accessibilityAddTraits(corner == option ? .isSelected : [])
    }
}

private struct CornerButton: View {
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        Button(action: action) {
            shape
                .fill(selected ? Theme.accent : hovering ? Theme.selected : Theme.surface)
                .overlay(shape.strokeBorder(selected ? Theme.accentEdge : Theme.lineStrong, lineWidth: selected ? 0.5 : 1))
                .frame(width: 34, height: 24)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .animation(Theme.change, value: selected)
        .animation(Theme.change, value: hovering)
        .onHover { hovering = $0 }
    }
}
