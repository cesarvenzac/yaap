import AppKit
@preconcurrency import Sparkle

/// Yaap's updates, through Sparkle (design/README.md, "Updates"). Sparkle asks
/// once, the second time Yaap opens, whether to check automatically; until you
/// say yes, Yaap never goes online. Only updates signed with the maintainer's
/// key install, and never while a card waits: the relaunch waits until no
/// card does (an update would end the bridges, and Claude would ask instead).
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    private let store: CardStore
    /// Sparkle's go-ahead to relaunch, held while cards wait.
    private var relaunchWhenIdle: Relaunch?

    /// Nil for a build without the update key (a development build).
    init?(store: CardStore, info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
        guard UpdateSettings.isConfigured(info) else { return nil }
        self.store = store
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    /// The setting: Sparkle keeps it, and asks for it the first time.
    var checksAutomatically: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    /// "Check for Updates…" in the menu: once, now, with Sparkle's window.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// The cards changed: a held relaunch goes ahead once none waits.
    func cardsChanged() {
        guard store.cards.isEmpty, let relaunch = relaunchWhenIdle else { return }
        relaunchWhenIdle = nil
        relaunch.go()
    }

    nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                             untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        let relaunch = Relaunch(go: installHandler)
        return MainActor.assumeIsolated {
            guard !store.cards.isEmpty else { return false }
            relaunchWhenIdle = relaunch
            return true
        }
    }
}

/// Sparkle's relaunch block. Sparkle calls its delegate on the main thread,
/// and Yaap calls the block back there too, so it never crosses threads.
private struct Relaunch: @unchecked Sendable {
    let go: () -> Void
}
