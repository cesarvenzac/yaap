import AppKit
import SwiftUI

/// The welcome window: what Yaap does, the plugin commands, a test request
/// and launch at login. Shown on first launch and from "Welcome…" in the menu.
@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    static let width: CGFloat = 540

    let model: WelcomeModel
    private var window: NSWindow?
    /// The app you were in, to go back to when the window closes.
    private var previousApp: NSRunningApplication?

    init(model: WelcomeModel) {
        self.model = model
    }

    func show() {
        let window = self.window ?? makeWindow()
        if !window.isVisible { window.center() }
        // Here too: macOS may not let Yaap come forward, and then the window
        // never becomes key.
        model.loginItem.refresh()
        Task { await model.check() }
        if let front = NSWorkspace.shared.frontmostApplication, front != .current {
            previousApp = front
        }
        // A menu-bar app isn't active by itself; a window you asked for is.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: NSWindowDelegate

    /// Checks again each time you come back to the window: you may have run
    /// the commands in a terminal, or changed Login Items in System Settings.
    func windowDidBecomeKey(_ notification: Notification) {
        model.loginItem.refresh()
        Task { await model.check(ifOlderThan: 2) }
    }

    /// Back to the app you were in, unless you've moved on already.
    func windowWillClose(_ notification: Notification) {
        defer { previousApp = nil }
        guard NSApp.isActive, let previousApp, !previousApp.isTerminated else { return }
        previousApp.activate()
    }

    private func makeWindow() -> NSWindow {
        let window = Self.makeWindow(model: model, onDone: { [weak self] in self?.window?.close() })
        window.delegate = self
        self.window = window
        return window
    }

    /// The window itself (the snapshot tests make one too).
    static func makeWindow(model: WelcomeModel, onDone: @escaping () -> Void) -> NSWindow {
        let hosting = NSHostingController(rootView: WelcomeView(model: model, onDone: onDone))
        hosting.sizingOptions = [.preferredContentSize]
        let window = WelcomeNSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Yaap"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        return window
    }
}

/// Escape and ⌘W close it: a menu-bar app has no menu bar to hold ⌘W.
private final class WelcomeNSWindow: NSWindow {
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

// MARK: - The model

@MainActor
@Observable
final class WelcomeModel {
    enum CLIState: Equatable {
        case checking
        case found(ClaudeCLI, version: String?)
        case missing
    }

    enum RunState: Equatable {
        case idle, running, succeeded, failed
    }

    enum TestState: Equatable {
        case idle
        case waiting
        case done(TestRequest.Outcome)
    }

    /// One command "Run them for me" ran, and what it printed.
    struct Ran: Equatable, Identifiable {
        let id: Int
        let command: String
        var output = ""
        /// Nil while it runs.
        var status: Int32?
    }

    var cli: CLIState = .checking
    /// Nil while checking.
    var plugin: PluginStatus?
    var run: RunState = .idle
    var ran: [Ran] = []
    var test: TestState = .idle
    /// The command just copied, for a moment.
    var copied: Int?

    let loginItem: LoginItem
    @ObservationIgnored private let bridge: String
    @ObservationIgnored private let socket: String
    @ObservationIgnored private var checking = false
    @ObservationIgnored private var lastCheck: Date?

    init(loginItem: LoginItem, bridge: String = YaapPaths.bundledBridge, socket: String = YaapPaths.socket) {
        self.loginItem = loginItem
        self.bridge = bridge
        self.socket = socket
    }

    var foundCLI: ClaudeCLI? {
        if case .found(let cli, _) = cli { return cli }
        return nil
    }

    var hasBridge: Bool { FileManager.default.isExecutableFile(atPath: bridge) }

    /// Looks for `claude` and the plugin. Read-only. What's on screen stays
    /// until the new answer is in, so checking again doesn't flicker.
    func check(ifOlderThan seconds: TimeInterval = 0) async {
        guard !checking, run != .running else { return }
        if let lastCheck, Date().timeIntervalSince(lastCheck) < seconds { return }
        checking = true
        defer {
            checking = false
            lastCheck = Date()
        }
        let before = (cli, plugin)
        guard let found = ClaudeCLI.find(searchPath: await ClaudeCLI.loginShellPath()) else {
            (cli, plugin) = (.missing, .unknown)
            logCheck(changedFrom: before)
            return
        }
        if foundCLI != found { (cli, plugin) = (.found(found, version: nil), nil) }
        async let version = found.version()
        async let status = found.pluginStatus()
        let (newVersion, newStatus) = await (version, status)
        (cli, plugin) = (.found(found, version: newVersion), newStatus)
        logCheck(changedFrom: before)
    }

    /// "Check again", with a spinner meanwhile.
    func checkAgain() async {
        cli = .checking
        plugin = nil
        await check()
    }

    private func logCheck(changedFrom before: (CLIState, PluginStatus?)) {
        guard before.0 != cli || before.1 != plugin else { return }
        let place = foundCLI.map { $0.onPath ? "on PATH" : "off PATH" } ?? "not found"
        Onboarding.log.info("Welcome: claude \(place, privacy: .public), plugin \(String(describing: self.plugin ?? .unknown), privacy: .public)")
    }

    func copy(_ index: Int) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Onboarding.display(Onboarding.pluginCommands[index]), forType: .string)
        copied = index
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copied == index { copied = nil }
        }
    }

    /// Runs the two plugin commands, in order, stopping at the first that
    /// fails. Only from the button.
    func runPluginCommands() async {
        guard let cli = foundCLI, run != .running else { return }
        run = .running
        ran = []
        for (index, command) in Onboarding.pluginCommands.enumerated() {
            ran.append(Ran(id: index, command: Onboarding.display(command)))
            let result = await CommandRun.run(
                executable: cli.path, arguments: Array(command.dropFirst()), environment: cli.environment,
                timeout: 180) { [weak self] text in
                    // A late piece after the end would repeat the output.
                    guard let self, self.ran[index].status == nil else { return }
                    self.ran[index].output += text
                }
            ran[index].output = result.output
            ran[index].status = result.status
            if result.status != 0 {
                run = .failed
                plugin = await cli.pluginStatus()
                return
            }
        }
        run = .succeeded
        plugin = await cli.pluginStatus()
    }

    /// A sample card in the panel, through the real bridge. Only from the
    /// button; you decide it in the panel like any other.
    func sendTestRequest() async {
        guard test != .waiting else { return }
        test = .waiting
        test = .done(await TestRequest.send(bridge: bridge, socket: socket))
    }
}

// MARK: - The view

struct WelcomeView: View {
    let model: WelcomeModel
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Header()
                .padding(.horizontal, 28)
                .padding(.top, 30)
                .padding(.bottom, 22)
            VStack(spacing: 10) {
                ClaudeStep(model: model)
                PluginStep(model: model)
                TestStep(model: model)
            }
            .padding(.horizontal, 20)
            Footer(model: model, onDone: onDone)
                .padding(.horizontal, 28)
                .padding(.top, 18)
                .padding(.bottom, 20)
        }
        .frame(width: WelcomeWindowController.width)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Header: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text("Welcome to Yaap").font(.system(size: 22, weight: .semibold))
            // What Yaap does, in two lines (the site's words).
            Text("A floating panel for Claude Code's permission requests and questions.\nAllow, deny or answer from any app, then get back to your work.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: Steps

/// A numbered step: its mark (number, tick or warning), title, status on the
/// right, and what to do.
private enum Mark: Equatable { case number(Int), done, warning, busy }

private struct Step<Detail: View>: View {
    let mark: Mark
    let title: String
    var status: String?
    @ViewBuilder var detail: Detail

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StepMark(mark: mark).padding(.top, 1)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 8)
                    if let status {
                        Text(status)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                    }
                }
                detail
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            shape.fill(Color.primary.opacity(0.04))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
        }
        .animation(Theme.change, value: mark)
        .accessibilityElement(children: .contain)
    }
}

private struct StepMark: View {
    let mark: Mark

    var body: some View {
        ZStack {
            switch mark {
            case .number(let n):
                Circle().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1.5)
                Text("\(n)").font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            case .done:
                Circle().fill(Color.green)
                Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
            case .warning:
                Circle().fill(Color.orange)
                Image(systemName: "exclamationmark").font(.system(size: 10.5, weight: .heavy)).foregroundStyle(.white)
            case .busy:
                ProgressView().controlSize(.small).scaleEffect(0.8)
            }
        }
        .frame(width: 20, height: 20)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .accessibilityHidden(true)
    }
}

/// Body text in a step.
private struct Note: View {
    let text: Text

    init(_ text: Text) { self.text = text }
    init(_ string: String) { text = Text(string) }

    var body: some View {
        text
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ClaudeStep: View {
    let model: WelcomeModel

    var body: some View {
        switch model.cli {
        case .checking:
            Step(mark: .busy, title: "Claude Code", status: "Checking…") {
                Note("Looking for the claude command on your shell's PATH.")
            }
        case .found(let cli, let version):
            Step(mark: cli.onPath ? .done : .warning, title: "Claude Code", status: version.map(Self.short)) {
                if cli.onPath {
                    Note(Text("Found ") + Text(verbatim: cli.displayPath).font(.system(size: 12, design: .monospaced)))
                } else {
                    Note(Text("Found ") + Text(verbatim: cli.displayPath).font(.system(size: 12, design: .monospaced))
                        + Text(", but it isn't on your shell's PATH, so typing claude in a terminal won't find it. Run them for me still works."))
                }
            }
        case .missing:
            Step(mark: .warning, title: "Claude Code", status: "Not found") {
                Note("Yaap couldn't find the claude command on your shell's PATH. Install Claude Code, then check again.")
                Button("Check again") { Task { await model.checkAgain() } }
                    .buttonStyle(PanelButtonStyle(kind: .secondary))
            }
        }
    }

    /// "2.1.332 (Claude Code)" → "Version 2.1.332".
    static func short(_ version: String) -> String {
        let number = version.split(separator: " ").first.map(String.init) ?? version
        return "Version \(number)"
    }
}

private struct PluginStep: View {
    let model: WelcomeModel

    var body: some View {
        Step(mark: mark, title: "Add the Yaap plugin", status: status) {
            switch model.plugin {
            case .installed?:
                Note("Installed. Claude Code sessions you start from now on ask through Yaap.")
            case .disabled?:
                Note(Text("Installed but turned off. Turn it on with ") + Text(verbatim: "claude plugin enable yaap@yaap").font(.system(size: 12, design: .monospaced)) + Text("."))
            default:
                Note("Run these two commands in a terminal, or let Yaap run them for you.")
            }
            VStack(spacing: 6) {
                ForEach(Onboarding.pluginCommands.indices, id: \.self) { index in
                    CommandRow(command: Onboarding.display(Onboarding.pluginCommands[index]),
                               copied: model.copied == index) { model.copy(index) }
                }
            }
            if model.plugin != .installed {
                HStack(spacing: 10) {
                    Button {
                        Task { await model.runPluginCommands() }
                    } label: {
                        HStack(spacing: 6) {
                            if model.run == .running { ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 12, height: 12) }
                            Text(model.run == .running ? "Running…" : "Run them for me")
                        }
                    }
                    .buttonStyle(PanelButtonStyle(kind: .secondary))
                    .disabled(model.foundCLI == nil || model.run == .running)
                    Note(model.foundCLI == nil ? "Needs the claude command." : "Runs exactly these, and shows what they print.")
                }
            }
            if !model.ran.isEmpty {
                Transcript(ran: model.ran)
            }
        }
    }

    private var mark: Mark {
        switch model.plugin {
        case nil: return model.cli == .checking ? .number(2) : .busy
        case .installed?: return .done
        case .disabled?: return .warning
        default: return model.run == .failed ? .warning : .number(2)
        }
    }

    private var status: String? {
        switch model.plugin {
        case .installed?: return "Installed"
        case .disabled?: return "Turned off"
        case .notInstalled?: return "Not installed"
        default: return nil
        }
    }
}

/// `$ command` in a dark block, with a Copy button.
private struct CommandRow: View {
    let command: String
    let copied: Bool
    let copy: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 8) {
            (Text(verbatim: "$ ").foregroundColor(Theme.prompt).fontWeight(.semibold) + Text(verbatim: command))
                .font(Theme.mono)
                .foregroundStyle(Theme.terminalText)
                .textSelection(.enabled)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: copy) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(width: 14, height: 14)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PanelButtonStyle(kind: .quiet))
            .help(copied ? "Copied" : "Copy")
            .accessibilityLabel(copied ? "Copied" : "Copy \(command)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 2)
        .padding(.vertical, 2)
        .background(shape.fill(Theme.terminal))
        .overlay(shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }
}

/// What "Run them for me" ran and printed, as a terminal would show it.
private struct Transcript: View {
    let ran: [WelcomeModel.Ran]

    var body: some View {
        TerminalBlock(maxHeight: 180) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(ran) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "$ ").foregroundColor(Theme.prompt).fontWeight(.semibold) + Text(verbatim: entry.command)
                        let output = CommandRun.plainText(entry.output).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !output.isEmpty {
                            Text(verbatim: output).foregroundStyle(Theme.terminalDim)
                        }
                        if let status = entry.status, status != 0 {
                            Text(verbatim: Self.describe(status)).foregroundStyle(Theme.removed)
                        }
                    }
                }
            }
        }
    }

    static func describe(_ status: Int32) -> String {
        switch status {
        case CommandRun.Result.timedOut: return "Stopped: it took more than 3 minutes."
        case CommandRun.Result.didNotStart: return "Couldn't start it."
        default: return "Exited with status \(status)."
        }
    }
}

private struct TestStep: View {
    let model: WelcomeModel

    var body: some View {
        Step(mark: mark, title: "Try it") {
            Note("Sends a sample request to the panel through Yaap's bridge, the way Claude Code does. Nothing runs, and nothing reaches Claude.")
            HStack(spacing: 10) {
                Button {
                    Task { await model.sendTestRequest() }
                } label: {
                    Text("Send a test request")
                }
                .buttonStyle(PanelButtonStyle(kind: .secondary))
                .disabled(model.test == .waiting || !model.hasBridge)
                result
            }
        }
    }

    @ViewBuilder private var result: some View {
        switch model.test {
        case .idle:
            if !model.hasBridge { Note("This build of Yaap has no bridge inside.") }
        case .waiting:
            Note("Waiting for you in the panel…")
        case .done(let outcome):
            switch outcome {
            case .allowed: Note("Allowed: Claude Code would have run it.")
            case .denied: Note("Denied: Claude Code would have been told no.")
            case .passed: Note("Claude Code would have asked as usual.")
            case .failed(let why): Note(Text(why).foregroundColor(.orange))
            }
        }
    }

    private var mark: Mark {
        switch model.test {
        case .done(.failed): return .warning
        case .done: return .done
        default: return .number(3)
        }
    }
}

// MARK: Footer

private struct Footer: View {
    let model: WelcomeModel
    let onDone: () -> Void

    var body: some View {
        let login = model.loginItem
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Launch Yaap at login", isOn: Binding(get: { login.isOn }, set: { login.set($0) }))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 13))
                if login.state == .needsApproval {
                    Button("Allow Yaap in System Settings › Login Items") { login.openSystemSettings() }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                }
                if let error = login.error {
                    Text(error).font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button("Done", action: onDone)
                .buttonStyle(PanelButtonStyle(kind: .primary))
                .keyboardShortcut(.defaultAction)
        }
    }
}
