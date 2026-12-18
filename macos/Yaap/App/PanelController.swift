import AppKit
import os
import SwiftUI
import YaapCore

/// The floating panel. It must never take focus from the app you're typing
/// in: it is a non-activating panel that is only ordered front, never made
/// key, and it becomes key only when you click into it.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    static let width: CGFloat = 420

    /// The setting "Show even in the app that asked".
    static let showEverywhereKey = "showInAskingApp"
    /// Where the panel sits: a corner, and the screen (its display ID).
    static let cornerKey = "panelCorner"
    static let screenKey = "panelScreen"

    /// The corner the panel sits in (design/README.md, "Where the panel sits").
    var corner: PanelCorner {
        PanelCorner(rawValue: defaults.string(forKey: Self.cornerKey) ?? "") ?? .standard
    }
    /// Called when the corner changes, from a throw or the settings window.
    var onCornerChange: ((PanelCorner) -> Void)?

    private let store: CardStore
    private let state = PanelState()
    private var panel: FloatingPanel?
    /// Moves and fades the panel, frame by frame.
    private var mover: PanelMover?
    /// Set while the panel fades out; a new card cancels the fade.
    private var hiding = false
    private var hosting: PanelHostingView<PanelView>?
    /// Shown from the menu with no cards: stays until hidden or used.
    private var shownByHand = false
    /// Shown from the menu while the asking app is in front: stays until
    /// another app comes to the front.
    private var forcedByHand = false
    /// The front card waits, hidden, because its app is in front.
    private(set) var isWaitingForAskingApp = false
    /// The bundle ID of the app in front.
    private let frontmostApp: () -> String?
    private let showEverywhere: () -> Bool
    /// The sound picked in Settings, or nil (off, the default).
    private let sound: () -> String?
    /// Where the corner and screen are kept (the tests keep their own).
    private let defaults: UserDefaults
    /// Played now; tests listen instead.
    var playSound: (String) -> Void = { PanelSound.play($0) }
    /// Said by VoiceOver; tests listen instead.
    var announce: (String) -> Void = { PanelController.postAnnouncement($0) }
    /// The last card announced, so each is said once.
    private var lastAnnounced: UUID?
    private var lastCount = 0
    private var lastChime = Date.distantPast
    /// Shows the key chips once ⌘ has been held a moment.
    private var keysSoon: Task<Void, Never>?
    private static let log = Logger(subsystem: "io.github.cesarvenzac.Yaap", category: "panel")

    init(
        store: CardStore,
        frontmostApp: @escaping () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier },
        showEverywhere: @escaping () -> Bool = { UserDefaults.standard.bool(forKey: PanelController.showEverywhereKey) },
        sound: @escaping () -> String? = { PanelSound.current },
        defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.frontmostApp = frontmostApp
        self.showEverywhere = showEverywhere
        self.sound = sound
        self.defaults = defaults
    }

    var isVisible: Bool { panel?.isVisible == true && !hiding }
    /// The panel's window, for the tests.
    var window: NSWindow? { panel }
    /// The edge the panel is tucked into, if it is.
    var tuckedEdge: PanelEdge? { state.tucked }
    /// The ⌘ key chips are showing.
    var showsKeys: Bool { state.showsKeys }

    /// Shows the panel when there's a card, unless you're in the app that
    /// asked (design/README.md, "When the panel shows"); hides it when
    /// there's none.
    func update() {
        let arrived = store.cards.count > lastCount
        lastCount = store.cards.count
        if store.cards.isEmpty {
            forcedByHand = false
            isWaitingForAskingApp = false // nothing waits any more: nothing to log
            if !shownByHand { hide() }
            return
        }
        shownByHand = false
        state.showsEmpty = false
        let waits = !forcedByHand && PanelVisibility.waits(
            askingApp: store.front?.request.hostBundleID, frontmostApp: frontmostApp(), showEverywhere: showEverywhere())
        setWaiting(waits)
        if waits {
            hide()
        } else {
            let wasVisible = isVisible
            show()
            if arrived && !wasVisible { chime() }
            announceFront()
        }
    }

    /// VoiceOver says the front card once it's on screen: the panel never
    /// takes the keys by itself, so this is how you learn it's there
    /// (design/README.md, Accessibility). Not while tucked away.
    private func announceFront() {
        guard state.tucked == nil, let card = store.front, card.id != lastAnnounced else { return }
        lastAnnounced = card.id
        announce(card.speech)
    }

    static func postAnnouncement(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    /// The sound, if one is picked: when a card arrives and the panel shows
    /// it, at most once every 2 s. Never while it waits in the app that
    /// asked, and never for a card joining a queue already on screen
    /// (design/README.md, "Sound").
    private func chime() {
        guard let name = sound(), Date().timeIntervalSince(lastChime) >= 2 else { return }
        lastChime = Date()
        playSound(name)
    }

    /// Another app came to the front: the panel may show or hide.
    func frontmostAppChanged() {
        forcedByHand = false
        update()
    }

    /// "Show panel" in the menu, or ⌃⌥Y: shows even while the asking app is in
    /// front, and takes the keys, so the panel can be used with the keyboard
    /// alone (design/README.md, "Keys"). It gives them back when it hides.
    func showByHand() {
        shownByHand = store.cards.isEmpty
        forcedByHand = !store.cards.isEmpty
        state.showsEmpty = store.cards.isEmpty
        setWaiting(false)
        if state.tucked != nil { untuck() }
        show()
        panel?.makeKey()
        announceFront()
    }

    private func setWaiting(_ waits: Bool) {
        guard waits != isWaitingForAskingApp else { return }
        isWaitingForAskingApp = waits
        // For the week of daily use: how often the rule holds the panel back.
        if waits {
            Self.log.notice("Panel waits: the app that asked is in front")
        } else {
            Self.log.notice("Panel shows: you're in another app")
        }
    }

    /// Fades out quickly (leaving is faster than arriving), then goes away.
    /// It next appears in its corner, untucked.
    func hide() {
        shownByHand = false
        guard let panel, let mover, panel.isVisible, !hiding else { return }
        hiding = true
        mover.fade(to: 0, duration: 0.12) { [weak self] in
            guard self?.hiding != false else { return } // shown again meanwhile
            self?.hiding = false
            self?.mover?.stop()
            panel.orderOut(nil)
            self?.state.tucked = nil
            self?.state.showsEmpty = false
        }
    }

    private func show() {
        let panel = self.panel ?? makePanel()
        if hiding {
            // A card arrived while fading out: fade back in where it is.
            hiding = false
            store.rearm()
            mover?.fade(to: 1, duration: 0.15)
        } else if !panel.isVisible {
            // Coming into view (perhaps after waiting while you were in the
            // app that asked): the buttons wait 0.4 s again.
            store.rearm()
            // The height of the card about to show, not of the last one.
            if let hosting {
                hosting.layoutSubtreeIfNeeded()
                fit(hosting.intrinsicContentSize)
            }
            placeOnScreen(panel)
            panel.alphaValue = 0
            // Front, but never key: the app you're typing in keeps the keyboard.
            panel.orderFrontRegardless()
            appear(panel)
        }
    }

    /// Fades in and settles 8 pt into its corner, in 200 ms: from above at the
    /// top, from below at the bottom (design/README.md, Motion). With Reduce
    /// Motion, a 150 ms fade.
    private func appear(_ panel: NSPanel) {
        guard let mover else { return }
        if Self.reduceMotion {
            return mover.fade(to: 1, duration: 0.15)
        }
        let target = panel.frame
        mover.place(target.offsetBy(dx: 0, dy: corner.isTop ? 8 : -8), fromTop: corner.isTop)
        mover.slide(to: target, fromTop: corner.isTop, duration: 0.2)
        mover.fade(to: 1, duration: 0.2)
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 160))
        panel.delegate = self
        self.panel = panel // before the content, which reports its size at once
        mover = PanelMover(window: panel, fromTop: corner.isTop)
        let root = PanelView(store: store, state: state, onHide: { [weak self] in self?.hide() }, onUntuck: { [weak self] in self?.untuck() })
        let hosting = PanelHostingView(rootView: root)
        // SwiftUI reports its ideal size; the panel follows it in `fit`, so
        // Auto Layout must not resize the window by itself.
        hosting.sizingOptions = [.intrinsicContentSize]
        for axis in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
            hosting.setContentHuggingPriority(.init(1), for: axis)
            hosting.setContentCompressionResistancePriority(.init(1), for: axis)
        }
        hosting.onIdealSizeChange = { [weak self] size in self?.fit(size) }
        self.hosting = hosting
        // Graphite draws its own solid card (and the cards waiting behind
        // it) on a clear window; the window's shadow follows their shape.
        let background = NSView()
        panel.onKey = { [weak self] kind in self?.state.press(kind) }
        panel.onPress = { [weak self] event in self?.press(event) }
        panel.onModifiers = { [weak self] flags in self?.modifiersChanged(flags) }
        hosting.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: background.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        panel.contentView = background
        return panel
    }

    /// Follows the content's height, growing away from its corner: at the
    /// top the top edge stays put, at the bottom the bottom edge, even
    /// mid-move.
    private func fit(_ size: CGSize) {
        guard let panel, let mover, size.height > 0 else { return }
        let visible = (panel.screen ?? savedScreen() ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let height = PanelPlacement.height(ceil(size.height), within: visible)
        guard abs(panel.frame.height - height) > 0.5 else { return }
        mover.resize(toHeight: height)
    }

    /// In its corner of its screen: the one you last chose, or the top-right
    /// corner of the main screen.
    private func placeOnScreen(_ panel: NSPanel) {
        let visible = (savedScreen() ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        mover?.place(PanelPlacement.frame(size: panel.frame.size, corner: corner, in: visible), fromTop: corner.isTop)
    }

    /// Moves the panel to a corner (from the settings window), on the screen
    /// it's on, and remembers it.
    func move(to corner: PanelCorner) {
        let screen = panel?.screen ?? savedScreen() ?? NSScreen.screens.first
        remember(corner, screen: screen)
        guard let panel, let mover, panel.isVisible, let screen else { return }
        if state.tucked != nil {
            state.tucked = nil
            store.rearm()
            settleShadowSoon()
        }
        let target = PanelPlacement.frame(size: panel.frame.size, corner: corner, in: screen.visibleFrame)
        if Self.reduceMotion {
            mover.place(target, fromTop: corner.isTop)
        } else {
            mover.slide(to: target, fromTop: corner.isTop)
        }
    }

    // MARK: Throwing and tucking

    /// You pressed on the panel away from its controls (DragHandle): a drag
    /// throws it; a click gives it the keyboard, or brings it back from a
    /// tuck. The drag itself never gives it the keyboard.
    private func press(_ down: NSEvent) {
        guard let panel, let mover else { return }
        let wasMoving = mover.isMoving
        mover.stop() // grabbed mid-flight: it stops under the pointer
        let drag = DragTrack(start: NSEvent.mouseLocation, frame: panel.frame, time: down.timestamp)
        panel.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration, mode: .eventTracking) { event, stop in
            MainActor.assumeIsolated {
                guard let event else {
                    stop.pointee = true
                    return
                }
                let point = NSEvent.mouseLocation
                drag.add(point, at: event.timestamp)
                if event.type == .leftMouseUp {
                    stop.pointee = true
                    self.letGo(drag, wasMoving: wasMoving)
                    return
                }
                if !drag.moving {
                    guard drag.distance(to: point) >= 3 else { return }
                    drag.moving = true
                    self.dragBegan()
                }
                let frame = drag.frame.offsetBy(dx: point.x - drag.start.x, dy: point.y - drag.start.y)
                self.mover?.place(frame, fromTop: self.mover?.fromTop ?? true)
            }
        }
    }

    private func dragBegan() {
        // Pulled out of a tuck: the card fades back in as you pull, and its
        // buttons wait again.
        if state.tucked != nil {
            state.tucked = nil
            store.rearm()
            settleShadowSoon()
        }
    }

    private func letGo(_ drag: DragTrack, wasMoving: Bool) {
        if drag.moving {
            release(velocity: drag.velocity)
        } else if state.tucked != nil {
            untuck()
        } else {
            if wasMoving { release(velocity: .zero) } // a click mid-flight lands it
            panel?.makeKey()
        }
    }

    /// You let go of the panel moving at `velocity` (points a second): it
    /// flies to the corner it was heading for, or tucks into an edge
    /// (design/README.md, "Where the panel sits").
    func release(velocity: CGVector) {
        guard let panel, let mover else { return }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        switch PanelPlacement.release(panel.frame, velocity: velocity, screens: screens.map(\.visibleFrame)) {
        case let .corner(corner, index):
            remember(corner, screen: screens[index])
            let target = PanelPlacement.frame(size: panel.frame.size, corner: corner, in: screens[index].visibleFrame)
            if Self.reduceMotion {
                mover.place(target, fromTop: corner.isTop)
            } else {
                mover.throwTo(target, fromTop: corner.isTop, velocity: velocity)
            }
        case let .tuck(edge, index, centerY):
            tuck(edge, on: screens[index], centerY: centerY, velocity: velocity)
        }
    }

    /// Tucks the panel into `edge` of `screen`, leaving its tab. The keyboard
    /// goes back to the app you were in.
    func tuck(_ edge: PanelEdge, on screen: NSScreen, centerY: CGFloat, velocity: CGVector = .zero) {
        guard let panel, let mover else { return }
        state.tucked = edge
        if panel.isKeyWindow {
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
        let target = PanelPlacement.tucked(size: panel.frame.size, edge: edge, centerY: centerY, in: screen.visibleFrame)
        if Self.reduceMotion {
            mover.place(target, fromTop: mover.fromTop)
        } else {
            mover.throwTo(target, fromTop: mover.fromTop, velocity: velocity)
        }
        settleShadowSoon()
    }

    /// Brings a tucked panel back to its corner; its buttons wait 0.4 s again.
    func untuck() {
        guard state.tucked != nil, let panel, let mover else { return }
        state.tucked = nil
        store.rearm()
        announceFront()
        guard let screen = panel.screen ?? savedScreen() ?? NSScreen.screens.first else { return }
        remember(corner, screen: screen)
        let target = PanelPlacement.frame(size: panel.frame.size, corner: corner, in: screen.visibleFrame)
        if Self.reduceMotion {
            mover.place(target, fromTop: corner.isTop)
        } else {
            mover.slide(to: target, fromTop: corner.isTop)
        }
        settleShadowSoon()
    }

    /// The window's shadow follows what's drawn: draw it again once the
    /// card's fade (160 ms) is done.
    private func settleShadowSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            MainActor.assumeIsolated { self?.panel?.invalidateShadow() }
        }
    }

    private func remember(_ corner: PanelCorner, screen: NSScreen?) {
        let changed = corner != self.corner
        defaults.set(corner.rawValue, forKey: Self.cornerKey)
        if let id = screen?.displayID { defaults.set(Int(id), forKey: Self.screenKey) }
        if changed { onCornerChange?(corner) }
    }

    /// The screen you last put the panel on, if it's still there.
    private func savedScreen() -> NSScreen? {
        guard let id = defaults.object(forKey: Self.screenKey) as? Int else { return nil }
        return NSScreen.screens.first { $0.displayID.map(Int.init) == id }
    }

    private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: Keys

    /// ⌘ alone, held 0.3 s while the panel has focus, shows the key chips;
    /// anything else hides them at once (design/README.md, Keys). The panel
    /// only hears modifier keys while it has focus.
    func modifiersChanged(_ flags: NSEvent.ModifierFlags) {
        keysSoon?.cancel()
        keysSoon = nil
        guard flags.intersection([.command, .option, .control, .shift]) == .command else {
            state.showsKeys = false
            return
        }
        keysSoon = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.state.showsKeys = true
        }
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        state.isKey = true
    }

    func windowDidResignKey(_ notification: Notification) {
        state.isKey = false
        keysSoon?.cancel()
        state.showsKeys = false
    }
}

/// One press on the panel: where it started, and the pointer's last 100 ms,
/// for the throw's speed.
@MainActor
private final class DragTrack {
    let start: CGPoint
    let frame: NSRect
    /// Past the 3 pt that still count as a click.
    var moving = false
    private var samples: [(time: TimeInterval, point: CGPoint)]

    init(start: CGPoint, frame: NSRect, time: TimeInterval) {
        self.start = start
        self.frame = frame
        samples = [(time, start)]
    }

    func add(_ point: CGPoint, at time: TimeInterval) {
        samples.append((time, point))
        samples.removeAll { time - $0.time > 0.1 }
    }

    func distance(to point: CGPoint) -> CGFloat {
        hypot(point.x - start.x, point.y - start.y)
    }

    /// Points a second over the last 100 ms: still, if you stopped before
    /// letting go.
    var velocity: CGVector {
        guard let first = samples.first, let last = samples.last, last.time - first.time > 0.01 else { return .zero }
        let time = CGFloat(last.time - first.time)
        return CGVector(dx: (last.point.x - first.point.x) / time, dy: (last.point.y - first.point.y) / time)
    }
}

extension NSScreen {
    /// The display's ID, to find the same screen again.
    var displayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// A panel that floats over every app, on every Space and over full-screen
/// apps, without activating Yaap (macos/README.md).
final class FloatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        // Yaap moves the panel itself (DragHandle, PanelController.press).
        // Movable by background would make the whole panel a drag region for
        // the window server, which then takes clicks meant for the buttons.
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    /// Borderless windows can't become key by default; clicking into the
    /// panel should make it key, so Return and Escape work there.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The number keys and ← while the panel has focus, for the question
    /// card. Return and Escape are the buttons' own shortcuts.
    var onKey: ((PanelKey.Kind) -> Void)?
    /// You pressed on the panel away from its controls (DragHandle).
    var onPress: ((NSEvent) -> Void)?
    /// The modifier keys changed while the panel has focus.
    var onModifiers: ((NSEvent.ModifierFlags) -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let kind = Self.panelKey(event), !(firstResponder is NSText) {
            onKey?(kind)
            return
        }
        if event.type == .flagsChanged {
            onModifiers?(event.modifierFlags)
        }
        super.sendEvent(event)
    }

    /// 1–9 and ←, without modifiers; anything else is AppKit's.
    static func panelKey(_ event: NSEvent) -> PanelKey.Kind? {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard modifiers.isEmpty else { return nil }
        if event.keyCode == 123 { return .back } // ←
        guard let character = event.charactersIgnoringModifiers?.first,
              let number = character.wholeNumberValue, (1...9).contains(number) else { return nil }
        return .number(number)
    }
}

/// Clicks work the first time, even though Yaap is never the active app, and
/// a click into the panel makes it key (keyboard shortcuts work only then).
final class PanelHostingView<Content: View>: NSHostingView<Content> {
    /// Called with SwiftUI's new ideal size whenever it changes.
    var onIdealSizeChange: ((CGSize) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { true }
    /// A see-through view counts as window background; clicks on the
    /// cards must reach their buttons.
    override var mouseDownCanMoveWindow: Bool { false }

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        // Read it once SwiftUI has finished this update.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.onIdealSizeChange?(self.intrinsicContentSize)
            }
        }
    }
}
