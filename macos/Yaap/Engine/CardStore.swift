import Darwin
import Foundation
import Observation
import os
import YaapCore

/// A request waiting for you, with what its card shows.
extension Card {
    /// What VoiceOver says for the card, and announces when it comes to the
    /// front (design/README.md, Accessibility).
    var speech: String {
        CardSpeech.summary(kind: kind, project: request.project, branch: branch, app: request.appName,
                           preview: preview, questions: questions)
    }
}

struct Card: Identifiable {
    /// The connection's ID: one card per waiting bridge.
    let id: UUID
    let request: Request
    let connection: Connection
    let preview: ToolPreview
    let alwaysAllow: [AlwaysAllowOption]
    let questions: [Question]
    /// The git branch of the session's project, for "who is asking".
    let branch: String?
    let receivedAt = Date()

    var kind: RequestKind { request.kind }

    /// For the log, never the payload: "a permission card from iTerm (cli),
    /// 4.2 s old".
    var logLabel: String {
        let app = request.appName ?? "an unknown app"
        let entrypoint = request.host["entrypoint"].string.map { " (\($0))" } ?? ""
        return String(format: "a %@ card from %@%@, %.1f s old", kind.rawValue, app, entrypoint, Date().timeIntervalSince(receivedAt))
    }

    init(request: Request, connection: Connection) {
        self.id = connection.id
        self.request = request
        self.connection = connection
        self.preview = ToolPreview(hook: request.hook)
        self.alwaysAllow = request.kind == .permission ? AlwaysAllow.offered(in: request.hook) : []
        self.questions = request.kind == .question ? Question.all(in: request.hook) : []
        self.branch = request.hook["cwd"].string.flatMap(GitBranch.current(in:))
    }
}

/// The cards, oldest first, and the rules for when they go away
/// (protocol/README.md, "When a card goes away"). Nothing here approves or
/// answers anything on its own: only `decide`, called from a click or a key
/// press on the panel, sends `allow` or `answer`.
@MainActor
@Observable
final class CardStore {
    /// Oldest first. The panel shows the first.
    private(set) var cards: [Card] = []
    /// When the front card reached the front. Its buttons work `armDelay`
    /// later, so a click meant for something else can't answer it.
    private(set) var frontSince = Date.distantPast

    let armDelay: TimeInterval
    /// Called after every change to `cards`.
    @ObservationIgnored var onChange: (() -> Void)?

    /// Events from the last few seconds. An event can arrive just before the
    /// request it settles (they come on separate connections), and `settles`
    /// compares `sentAt`, so a request is checked against these too.
    @ObservationIgnored private var recentEvents: [(event: Event, at: Date)] = []
    private static let recentEventWindow: TimeInterval = 10
    /// Each card's life (arrived, answered, withdrawn and why, how long it
    /// waited) at `notice`, which macOS keeps on disk; `info` lives only in
    /// memory and was gone within hours. These lines hold the card's kind,
    /// app and timing, never its command, paths or content.
    private static let log = Logger(subsystem: "io.github.cesarvenzac.Yaap", category: "cards")

    init(armDelay: TimeInterval = 0.4) {
        self.armDelay = armDelay
    }

    var front: Card? { cards.first }

    var isFrontArmed: Bool { Date() >= frontSince.addingTimeInterval(armDelay) }

    // MARK: From the socket

    func handle(_ event: ServerEvent) {
        switch event {
        case .message(.request(let request), let connection):
            receive(request, on: connection)
        case .message(.unsupported(let id, let version), let connection):
            Self.log.notice("Passed a request in protocol version \(version.serialized(), privacy: .public)")
            reply(.pass, id: id, on: connection)
        case .message(.event(let event), _):
            receive(event)
        case .closed(let connection):
            // The hook timed out or Claude Code stopped: nobody to answer.
            if let card = cards.first(where: { $0.id == connection.id }) {
                Self.log.notice("Withdrew \(card.logLabel, privacy: .public): its bridge went away")
                remove(where: { $0.id == connection.id })
            }
        }
    }

    private func receive(_ request: Request, on connection: Connection) {
        if YaapProtocol.isHostInternalTool(request.hook) {
            // The Desktop app's own tools have their own UI there (rule 7).
            reply(.pass, id: request.id, on: connection)
            return
        }
        if request.kind == .question, !YaapProtocol.isQuestion(request.hook) {
            reply(.pass, id: request.id, on: connection)
            return
        }
        pruneRecentEvents()
        if let settled = recentEvents.lazy.compactMap({ Cards.settles(request, by: $0.event) }).first {
            Self.log.notice("Passed a request already settled (\(settled.rawValue, privacy: .public))")
            reply(.pass, id: request.id, on: connection)
            return
        }
        change {
            cards.append(Card(request: request, connection: connection))
        }
        Self.log.notice("New \(request.kind.rawValue, privacy: .public) card from \(request.appName ?? "an unknown app", privacy: .public), \(self.cards.count) waiting")
    }

    private func receive(_ event: Event) {
        // Event names only (never their content), and only at debug level.
        Self.log.debug("Event \(event.name ?? "?", privacy: .public) from \(event.host["app"].string ?? "?", privacy: .public)")
        pruneRecentEvents()
        recentEvents.append((event, Date()))
        let settled = cards.compactMap { card in Cards.settles(card.request, by: event).map { (card, $0) } }
        guard !settled.isEmpty else { return }
        for (card, why) in settled {
            Self.log.notice("Withdrew \(card.logLabel, privacy: .public): \(why.rawValue, privacy: .public) (\(event.name ?? "?", privacy: .public))")
            reply(.pass, id: card.request.id, on: card.connection)
        }
        let ids = Set(settled.map(\.0.id))
        remove(where: { ids.contains($0.id) })
    }

    private func pruneRecentEvents() {
        let cutoff = Date().addingTimeInterval(-Self.recentEventWindow)
        recentEvents.removeAll { $0.at < cutoff }
        if recentEvents.count > 500 { recentEvents.removeFirst(recentEvents.count - 500) }
    }

    // MARK: From you

    /// Sends your answer for the front card. Returns false, and sends
    /// nothing, if the card isn't at the front, its buttons aren't armed yet,
    /// or the decision doesn't fit it (for example an "always allow" rule
    /// Claude didn't suggest).
    @discardableResult
    func decide(_ id: Card.ID, _ decision: Decision) -> Bool {
        guard let card = front, card.id == id, isFrontArmed else { return false }
        switch (card.kind, decision) {
        case (.permission, .allow(let rules)):
            guard rules.allSatisfy({ rule in card.alwaysAllow.contains { $0.suggestion == rule } }) else { return false }
        case (.permission, .deny), (.question, .answer), (_, .pass):
            break
        default:
            return false
        }
        if case .answer(let answers) = decision, answers.isEmpty { return false }
        reply(decision, id: card.request.id, on: card.connection)
        remove(where: { $0.id == id })
        Self.log.notice("Sent \(decision.action, privacy: .public) for \(card.logLabel, privacy: .public)")
        return true
    }

    /// Withdraws the cards of sessions whose `claude` process has exited
    /// (`host.claudePid`). Called every few seconds.
    func withdrawEndedSessions(isRunning: (Int32) -> Bool = CardStore.processIsRunning) {
        let ended = cards.filter { card in card.request.claudePID.map { !isRunning($0) } ?? false }
        guard !ended.isEmpty else { return }
        for card in ended {
            reply(.pass, id: card.request.id, on: card.connection)
        }
        let ids = Set(ended.map(\.id))
        remove(where: { ids.contains($0.id) })
        Self.log.notice("Withdrew \(ended.count) card(s): Claude exited")
    }

    nonisolated static func processIsRunning(_ pid: Int32) -> Bool {
        guard pid > 0 else { return true }
        // EPERM means it exists but isn't ours: still running.
        return kill(pid, 0) == 0 || errno != ESRCH
    }

    /// The panel just came into view (perhaps after waiting while you were in
    /// the app that asked): the front card's buttons wait `armDelay` again,
    /// so a click meant for something else can't answer it.
    func rearm() {
        if front != nil { frontSince = Date() }
    }

    /// Answers every waiting bridge with `pass`, so Claude asks as usual.
    func passAll() {
        for card in cards { reply(.pass, id: card.request.id, on: card.connection) }
        change { cards.removeAll() }
    }

    // MARK: Helpers

    private func reply(_ decision: Decision, id: String, on connection: Connection) {
        connection.send(decision.line(id: id))
        connection.close()
    }

    @discardableResult
    private func remove(where shouldRemove: (Card) -> Bool) -> Bool {
        guard cards.contains(where: shouldRemove) else { return false }
        change { cards.removeAll(where: shouldRemove) }
        return true
    }

    private func change(_ body: () -> Void) {
        let before = front?.id
        body()
        if front?.id != before { frontSince = Date() }
        onChange?()
    }
}
