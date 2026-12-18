import AppKit
import os
import SwiftUI
import YaapCore

@main
struct YaapApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: delegate.model)
        } label: {
            MenuBarLabel(store: delegate.model.store)
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }
}

/// Starts the socket server, links the bridge and keeps the panel in step
/// with the cards.
@MainActor
@Observable
final class AppModel {
    /// Shown once, on first launch; then from "Welcome…" in the menu.
    private static let welcomeShownKey = "welcomeShown"

    let store = CardStore()
    let loginItem = LoginItem()
    /// Where the panel sits, the sound, "Show even in the app that asked".
    let settings: SettingsModel
    private(set) var bridge: BridgeInstaller.Outcome?
    @ObservationIgnored private var server: SocketServer?
    @ObservationIgnored private lazy var panel = PanelController(store: store)
    @ObservationIgnored private lazy var welcome = WelcomeWindowController(model: WelcomeModel(loginItem: loginItem))
    @ObservationIgnored private lazy var settingsWindow = SettingsWindowController(model: settings)

    init() {
        settings = SettingsModel(loginItem: loginItem)
    }
    @ObservationIgnored private var timer: Timer?
    /// ⌃⌥Y, while the setting is on.
    @ObservationIgnored private var focusKey: HotKey?
    /// Updates through Sparkle; nil for a build without the update key.
    @ObservationIgnored private(set) var updater: Updater?
    private static let log = Logger(subsystem: "io.github.cesarvenzac.Yaap", category: "app")

    func start() {
        // A bridge that quits mid-write must not take Yaap down with it.
        signal(SIGPIPE, SIG_IGN)

        do {
            try YaapPaths.makePrivateFolder(YaapPaths.folder)
        } catch {
            fail("Yaap can't create its folder", error.localizedDescription)
            return
        }
        bridge = BridgeInstaller.install()
        Self.log.info("Bridge: \(String(describing: self.bridge!), privacy: .public)")

        let store = self.store
        let server = SocketServer(path: YaapPaths.socket) { event in
            DispatchQueue.main.async { MainActor.assumeIsolated { store.handle(event) } }
        }
        do {
            try server.start()
        } catch SocketServer.StartError.alreadyRunning {
            fail("Yaap is already running", "Another copy of Yaap is answering Claude Code. This one will quit.")
            return
        } catch {
            fail("Yaap can't listen for Claude Code", error.localizedDescription)
            return
        }
        self.server = server
        // Updates (design/README.md, "Updates"): only a build with the key.
        updater = Updater(store: store)
        if let updater {
            settings.updates = (get: { updater.checksAutomatically }, set: { updater.checksAutomatically = $0 })
        }
        store.onChange = { [weak self] in
            self?.panel.update()
            self?.updater?.cardsChanged()
        }
        // The settings window moves the panel, and a drag to another corner
        // shows there; the setting re-checks whether it shows.
        let settings = self.settings
        settings.onCorner = { [weak self] corner in
            if self?.panel.corner != corner { self?.panel.move(to: corner) }
        }
        settings.onShowEverywhere = { [weak self] in self?.panel.update() }
        settings.onFocusShortcut = { [weak self] in self?.updateFocusShortcut() }
        updateFocusShortcut()
        panel.onCornerChange = { corner in
            if settings.corner != corner { settings.corner = corner }
        }

        // You switched apps: the panel shows if you left the app that asked,
        // and waits again if you went back to it.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panel.frontmostAppChanged() }
        }

        // A session whose `claude` process has gone can't be waiting any more.
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated { store.withdrawEndedSessions() }
        }

        // Launch at login can change in System Settings: read it again
        // whenever the menu opens.
        let loginItem = self.loginItem
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { loginItem.refresh() }
        }

        if !UserDefaults.standard.bool(forKey: Self.welcomeShownKey) {
            UserDefaults.standard.set(true, forKey: Self.welcomeShownKey)
            showWelcome()
        }
    }

    func stop() {
        timer?.invalidate()
        store.passAll()
        server?.stop()
    }

    func showPanel() {
        panel.showByHand()
    }

    /// Registers ⌃⌥Y while the setting is on, and gives it back when it's off.
    func updateFocusShortcut() {
        if settings.focusShortcut {
            guard focusKey == nil else { return }
            focusKey = HotKey(key: HotKey.focusPanel.key, modifiers: HotKey.focusPanel.modifiers) { [weak self] in
                self?.showPanel()
            }
            if focusKey == nil { Self.log.notice("⌃⌥Y is taken by another app") }
        } else {
            focusKey?.unregister()
            focusKey = nil
        }
    }

    func checkForUpdates() {
        updater?.checkForUpdates()
    }

    func showWelcome() {
        welcome.show()
    }

    func showSettings() {
        settingsWindow.show()
    }

    /// Both plugin commands, joined with `&&`, to paste into a terminal.
    func copyInstallCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Onboarding.pluginCommandLine, forType: .string)
    }

    private func fail(_ title: String, _ detail: String) {
        Self.log.error("\(title, privacy: .public): \(detail, privacy: .public)")
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.alertStyle = .warning
        NSApp.activate()
        alert.runModal()
        NSApp.terminate(nil)
    }
}

private struct MenuBarLabel: View {
    let store: CardStore

    var body: some View {
        // Yaap's ツ, a template image so the menu bar tints it; the number of
        // waiting cards beside it when Claude needs you.
        let count = store.cards.count
        if count > 0 {
            HStack(spacing: 3) {
                Image("MenuBarIcon")
                Text("\(count)")
            }
            .accessibilityLabel("Yaap, \(count) waiting")
        } else {
            Image("MenuBarIcon")
                .accessibilityLabel("Yaap")
        }
    }
}

private struct MenuContent: View {
    let model: AppModel

    var body: some View {
        let count = model.store.cards.count
        Text(count == 0 ? "No requests waiting" : count == 1 ? "1 request waiting" : "\(count) requests waiting")
        if let note = bridgeNote {
            Text(note)
        }
        Divider()
        Button("Show panel") { model.showPanel() }
            .keyboardShortcut(model.settings.focusShortcut ? KeyboardShortcut("y", modifiers: [.control, .option]) : nil)
        Button("Settings…") { model.showSettings() }
            .keyboardShortcut(",")
        if model.updater != nil {
            Button("Check for Updates…") { model.checkForUpdates() }
        }
        Button("Welcome…") { model.showWelcome() }
        Button("Copy plugin install commands") { model.copyInstallCommand() }
        Divider()
        Toggle("Show Even in the App That Asked", isOn: Binding(get: { model.settings.showEverywhere }, set: { model.settings.showEverywhere = $0 }))
        Toggle("Launch at Login", isOn: Binding(get: { model.loginItem.isOn }, set: { model.loginItem.set($0) }))
        if model.loginItem.state == .needsApproval {
            Button("Allow in Login Items…") { model.loginItem.openSystemSettings() }
        }
        if let error = model.loginItem.error {
            Text("Couldn't change Launch at Login: \(error)")
        }
        Divider()
        Button("Quit Yaap") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Only when the plugin's hooks can't find the bridge through the app.
    private var bridgeNote: String? {
        switch model.bridge {
        case .notBundled?: return "This build has no bridge inside (build it with Rust installed)"
        case .translocated?: return "Move Yaap to Applications so Claude Code can find it"
        case .failed(let reason)?: return "Couldn't link the bridge: \(reason)"
        default: return nil
        }
    }
}
