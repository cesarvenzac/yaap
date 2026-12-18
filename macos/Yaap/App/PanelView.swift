import AppKit
import SwiftUI
import YaapCore

/// What the cards need to know about the panel itself.
@MainActor
@Observable
final class PanelState {
    /// The panel has keyboard focus (you clicked into it): Return, Escape and
    /// the number keys work, and the number hints show.
    var isKey = false
    /// ⌘ held a moment while the panel has focus: the buttons show their keys.
    var showsKeys = false
    /// Tucked into this edge of the screen: only the tab shows.
    var tucked: PanelEdge?
    /// Shown from the menu with nothing waiting: "Nothing waiting" shows.
    /// Otherwise an empty queue draws nothing, so the panel keeps the last
    /// card's height while it fades out.
    var showsEmpty = false
    /// The last number or ← pressed while the panel had focus.
    private(set) var key: PanelKey?

    func press(_ kind: PanelKey.Kind) {
        key = PanelKey(kind: kind)
    }
}

/// A key the panel handles itself (Return and Escape are button shortcuts).
struct PanelKey: Equatable {
    enum Kind: Equatable {
        /// 1–9: pick that option.
        case number(Int)
        /// ←: the previous question.
        case back
    }

    let kind: Kind
    let id = UUID()
}

/// The panel's content: the front card, with the cards waiting behind it.
struct PanelView: View {
    let store: CardStore
    let state: PanelState
    let onHide: () -> Void
    /// The tab's VoiceOver action; a click on the tab reaches PanelController
    /// through DragHandle.
    var onUntuck: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let depth = min(max(store.cards.count - 1, 0), 2)
        let tucked = state.tucked != nil
        VStack(alignment: .leading, spacing: 0) {
            if let card = store.front {
                ZStack(alignment: .top) {
                    CardView(card: card, waiting: store.cards.count, store: store, state: state)
                        // VoiceOver: the card in a sentence, then its parts.
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(card.speech)
                        .id(card.id) // fresh state (answers, step, armed buttons) for each card
                        .transition(cardTransition)
                }
                .background(alignment: .top) { WaitingCards(depth: depth) }
                .animation(Theme.enter, value: card.id)
            } else if state.showsEmpty {
                EmptyPanel(onHide: onHide)
            }
        }
        .padding(.bottom, CGFloat(depth) * Theme.stackStep)
        .animation(reduceMotion ? nil : Theme.enter, value: depth)
        // Tucked, the card fades out and nothing on it can be pressed.
        .opacity(tucked ? 0 : 1)
        .allowsHitTesting(!tucked)
        .disabled(tucked)
        .accessibilityHidden(tucked)
        .animation(Theme.change, value: tucked)
        .frame(width: PanelController.width, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: state.tucked == .left ? .trailing : .leading) {
            if let edge = state.tucked {
                TuckTab(edge: edge, count: store.cards.count, onOpen: onUntuck)
                    .transition(.opacity.animation(Theme.change))
            }
        }
        // Anywhere that isn't a control moves the panel.
        .background(DragHandle())
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// The answered card leaves upward (140 ms); the next one rises from where
    /// it waited in the stack (220 ms). With Reduce Motion, fades.
    private var cardTransition: AnyTransition {
        if reduceMotion {
            return .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.15)),
                               removal: .opacity.animation(.easeOut(duration: 0.1)))
        }
        return .asymmetric(
            insertion: .modifier(active: CardMotion(y: Theme.stackStep, scale: 0.96, opacity: 0), identity: CardMotion())
                .animation(Theme.enter),
            removal: .modifier(active: CardMotion(y: -6, scale: 0.98, opacity: 0), identity: CardMotion())
                .animation(Theme.exit)
        )
    }
}

private struct CardMotion: ViewModifier {
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var opacity: Double = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale, anchor: .bottom)
            .offset(y: y)
            .opacity(opacity)
    }
}

/// Up to two card edges peeking out under the front card. A card joining
/// slides out from under it; the front card never moves.
private struct WaitingCards: View {
    let depth: Int

    var body: some View {
        ZStack {
            edge
                .scaleEffect(depth >= 2 ? 0.92 : 0.96, anchor: .bottom)
                .offset(y: depth >= 2 ? 2 * Theme.stackStep : Theme.stackStep)
                .opacity(depth >= 2 ? 0.7 : 0)
            edge
                .scaleEffect(depth >= 1 ? 0.96 : 1, anchor: .bottom)
                .offset(y: depth >= 1 ? Theme.stackStep : 0)
                .opacity(depth >= 1 ? 1 : 0)
        }
        .accessibilityHidden(true)
    }

    private var edge: some View {
        RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
            .fill(Theme.ghost)
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).strokeBorder(Theme.edge, lineWidth: 0.5))
    }
}

private struct EmptyPanel: View {
    let onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(decorative: "MenuBarIcon").foregroundStyle(Theme.accent)
                Text("Nothing waiting").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer()
            }
            Text("Claude Code's permission requests and questions show up here. Throw the panel toward a corner to move it.")
                .font(Theme.label)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Hide", action: onHide)
                    .buttonStyle(PanelButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.5))
    }
}

// MARK: - A card: three bands

struct CardView: View {
    let card: Card
    /// How many cards wait, this one included.
    let waiting: Int
    let store: CardStore
    let state: PanelState
    /// Buttons work only `store.armDelay` after the card reached the front.
    @State private var armed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            CardStrip(card: card, waiting: waiting)
            switch card.kind {
            case .permission: PermissionCard(card: card, store: store, armed: armed, keysShown: state.showsKeys)
            case .question: QuestionCard(card: card, store: store, state: state, armed: armed)
            }
        }
        .background(Theme.surface)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 0.5))
        // Again whenever the card comes back into view (CardStore.rearm).
        .task(id: ArmKey(card: card.id, since: store.frontSince)) {
            armed = store.isFrontArmed
            guard !armed else { return }
            let wait = store.frontSince.addingTimeInterval(store.armDelay).timeIntervalSinceNow
            try? await Task.sleep(for: .seconds(max(0, wait) + 0.01))
            armed = true // `decide` checks again
        }
    }
}

private struct ArmKey: Equatable {
    let card: UUID
    let since: Date
}

/// Band 1: who is asking, and from where.
private struct CardStrip: View {
    let card: Card
    let waiting: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 7) {
                AppIcon(request: card.request)
                Text(verbatim: card.request.project ?? "Claude Code")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let branch = card.branch {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.triangle.branch").font(.system(size: 9.5, weight: .medium))
                        Text(verbatim: branch).font(Theme.monoSmall).lineLimit(1).truncationMode(.middle)
                    }
                    .foregroundStyle(Theme.muted)
                    .layoutPriority(-1)
                }
                Spacer(minLength: 8)
                if waiting > 1 {
                    Text(verbatim: "1/\(waiting)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(Theme.muted)
                        .animation(Theme.change, value: waiting)
                        .accessibilityLabel("First of \(waiting) waiting")
                }
            }
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(verbatim: whereFrom(at: context.date))
                    .font(Theme.meta)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 23)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.strip)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    /// "Fix the queue · iTerm · just now": the session's title when it has
    /// one (design/README.md, "Who is asking").
    private func whereFrom(at now: Date) -> String {
        [card.request.sessionTitle, card.request.appName, Self.age(since: card.receivedAt, now: now)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func age(since: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(since))
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(Int(seconds / 60)) min ago" }
        return "\(Int(seconds / 3600)) h ago"
    }
}

/// The session's app icon, or a terminal glyph when Yaap can't tell.
private struct AppIcon: View {
    let request: Request

    var body: some View {
        if let icon = HostApp.icon(for: request) {
            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
        } else {
            Text(verbatim: ">_")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(hex: 0xE8E7E4))
                .frame(width: 16, height: 16)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x1D1D1C)))
                .accessibilityHidden(true) // the app is named in words beside it
        }
    }
}

/// Band 3: your answer, under a hairline.
private struct Footer<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) { content }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// "Answer in iTerm ↗": Claude asks as usual, and its app comes forward.
private struct AnswerInButton: View {
    let card: Card
    let store: CardStore
    let keysShown: Bool

    var body: some View {
        let app = card.request.appName ?? "Claude"
        Button {
            if store.decide(card.id, .pass) { HostApp.bringForward(card.request) }
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: "Answer in \(app)")
                Image(systemName: "arrow.up.forward").font(.system(size: 9.5, weight: .semibold))
            }
        }
        .buttonStyle(PanelButtonStyle(kind: .quiet))
        .keyChip("esc", shown: keysShown)
        .padding(.leading, -6)
        .keyboardShortcut(.cancelAction)
        .help("Close this card and answer in \(app) instead (Escape)")
    }
}

/// Two labels in one place: the button keeps the wider one's width, and the
/// change crossfades with a 2 pt blur, so nothing shifts.
private struct SwapLabel: View {
    let first: String
    let second: String
    let showSecond: Bool

    var body: some View {
        ZStack {
            Text(verbatim: first).opacity(showSecond ? 0 : 1).blur(radius: showSecond ? 2 : 0)
            Text(verbatim: second).opacity(showSecond ? 1 : 0).blur(radius: showSecond ? 0 : 2)
        }
        .animation(Theme.swap, value: showSecond)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showSecond ? second : first)
    }
}

/// The small label over the title ("Bash command", "Question 2 of 3"), the
/// title, and anything at their right (`+3 −2`, the progress).
private struct KindTitle<Trailing: View>: View {
    let kind: String
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 10) {
                Text(verbatim: kind).font(Theme.kind).foregroundStyle(Theme.muted)
                Spacer(minLength: 8)
                trailing
            }
            Text(verbatim: title)
                .font(Theme.title)
                .tracking(-0.15)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

extension KindTitle where Trailing == EmptyView {
    init(kind: String, title: String) {
        self.init(kind: kind, title: title) { EmptyView() }
    }
}

// MARK: - Permission

private struct PermissionCard: View {
    let card: Card
    let store: CardStore
    let armed: Bool
    /// ⌘ is held: the buttons show their keys.
    let keysShown: Bool
    /// The "always allow" options ticked, by index.
    @State private var always: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                PreviewView(preview: card.preview)
                ForEach(Array(card.alwaysAllow.enumerated()), id: \.offset) { index, option in
                    AlwaysAllowRow(option: option, ticked: always.contains(index)) {
                        if always.contains(index) { always.remove(index) } else { always.insert(index) }
                    }
                    .disabled(!armed)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)

            Footer {
                AnswerInButton(card: card, store: store, keysShown: keysShown)
                Spacer(minLength: 8)
                Button(isPlan ? "Keep planning" : "Deny") {
                    store.decide(card.id, .deny(message: isPlan ? "Not yet: keep planning." : nil))
                }
                .buttonStyle(PanelButtonStyle(kind: .secondary))
                Button {
                    let rules = always.sorted().map { card.alwaysAllow[$0].suggestion }
                    store.decide(card.id, .allow(updatedPermissions: rules))
                } label: {
                    if card.alwaysAllow.isEmpty {
                        Text(isPlan ? "Approve" : "Allow")
                    } else {
                        SwapLabel(first: "Allow", second: "Always allow", showSecond: !always.isEmpty)
                    }
                }
                .buttonStyle(PanelButtonStyle(kind: .primary, minWidth: 104))
                .keyChip("↩", shown: keysShown)
                .keyboardShortcut(.defaultAction)
                .help("Return")
            }
            .disabled(!armed)
        }
    }
}

extension PermissionCard {
    /// A plan's buttons are Claude's own words: Keep planning, Approve.
    var isPlan: Bool {
        if case .plan = card.preview { return true }
        return false
    }
}

/// "☐ Always allow `npm test` in this project": ticking it turns Allow into
/// Always allow, so a lasting rule takes two deliberate actions.
private struct AlwaysAllowRow: View {
    let option: AlwaysAllowOption
    let ticked: Bool
    let toggle: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ChoiceMark(selected: ticked, multiple: true)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                option.segments.reduce(Text(verbatim: "")) { text, segment in
                    text + (segment.isCode
                        ? Text(verbatim: segment.text).font(.system(size: 12, design: .monospaced)).foregroundColor(Theme.ink)
                        : Text(verbatim: segment.text))
                }
                .font(Theme.label)
                .foregroundStyle(Theme.sub)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        // A checkbox for VoiceOver, worded without the code's backticks.
        .accessibilityLabel(option.segments.map(\.text).joined())
        .accessibilityAddTraits(ticked ? [.isToggle, .isSelected] : .isToggle)
    }
}

private struct PreviewView: View {
    let preview: ToolPreview
    @State private var expanded = false

    var body: some View {
        switch preview {
        case .command(let command, let description):
            let lines = Highlight.lines(command).lines
            KindTitle(kind: "Bash command", title: Self.title(description, else: command))
            CodeBlock {
                Text(verbatim: "$ ").foregroundColor(Theme.prompt).fontWeight(.semibold)
                    + Text(verbatim: folded(lines).joined(separator: "\n"))
            }
            .accessibilityLabel(folded(lines).joined(separator: "\n")) // the command, without "dollar"
            fold(lines.count)
        case .edit(let file, let old, let new, let replaceAll):
            let diff = WordDiff.lines(old: old, new: new)
            let added = diff.filter { $0.kind == .added }.count
            KindTitle(kind: replaceAll ? "Edit · every occurrence" : "Edit", title: Self.fileName(file)) {
                (Text(verbatim: "+\(added)").foregroundColor(Theme.plus) + Text(verbatim: " ") + Text(verbatim: "−\(diff.count - added)").foregroundColor(Theme.minus))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .monospacedDigit()
            }
            CodeBlock(padded: false) {
                VStack(alignment: .leading, spacing: 0) {
                    PathLine(path: file)
                    let language = Syntax.language(forPath: file)
                    ForEach(Array(folded(diff).enumerated()), id: \.offset) { _, line in DiffRow(line: line, language: language) }
                }
            }
            fold(diff.count)
        case .write(let file, let content):
            let lines = Highlight.lines(content)
            let count = ToolPreview.lineCount(content)
            KindTitle(kind: "Write", title: Self.fileName(file)) {
                Text(verbatim: count == 1 ? "1 line" : "\(count) lines")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            CodeBlock(padded: false) {
                VStack(alignment: .leading, spacing: 0) {
                    PathLine(path: file)
                    NumberedLines(lines: folded(lines.lines), total: lines.lines.count, language: Syntax.language(forPath: file))
                }
            }
            fold(lines.lines.count)
        case .notebook(let file, let cell, let source, let mode):
            let lines = Highlight.lines(source)
            KindTitle(kind: Self.notebookKind(mode), title: Self.fileName(file)) {
                if let cell {
                    Text(verbatim: cell.lowercased().hasPrefix("cell") ? cell : "cell \(cell)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            CodeBlock(padded: false) {
                VStack(alignment: .leading, spacing: 0) {
                    PathLine(path: file)
                    if mode != .delete {
                        NumberedLines(lines: folded(lines.lines), total: lines.lines.count, language: Syntax.language(forPath: file))
                    }
                }
            }
            if mode != .delete { fold(lines.lines.count) }
        case .read(let file):
            KindTitle(kind: "Read", title: Self.fileName(file))
            CodeBlock { Text(verbatim: (file as NSString).abbreviatingWithTildeInPath) }
        case .search(let query):
            KindTitle(kind: "Web search", title: query)
        case .plan(let plan):
            let lines = Self.planBody(PlanText.lines(plan))
            KindTitle(kind: "Plan", title: ToolPreview.planTitle(plan) ?? "Claude's plan")
            PlanBlock(lines: folded(lines))
            fold(lines.count)
        case .fetch(let url):
            KindTitle(kind: "Fetch", title: URLComponents(string: url)?.host ?? url)
            CodeBlock { URLText(url: url) }
        case .tool(let name, let server, let input):
            let lines = Highlight.lines(input).lines
            KindTitle(kind: server.map { "MCP · \($0)" } ?? "Tool", title: server == nil ? name : Self.shortName(name))
            CodeBlock { Text(Highlight.json(folded(lines).joined(separator: "\n"))) }
            fold(lines.count)
        }
    }

    /// Up to `Highlight.foldAfter` lines while folded.
    private func folded<T>(_ items: [T]) -> [T] {
        expanded ? items : Array(items.prefix(Highlight.foldAfter))
    }

    @ViewBuilder private func fold(_ count: Int) -> some View {
        if !expanded && count > Highlight.foldAfter {
            ShowAllButton(count: count) { expanded = true }
        }
    }

    /// Claude's own words first; the command's first line if it gave none.
    static func title(_ description: String?, else command: String) -> String {
        if let description, !description.trimmingCharacters(in: .whitespaces).isEmpty { return description }
        return String(command.split(separator: "\n").first ?? Substring(command))
    }

    static func fileName(_ path: String) -> String { (path as NSString).lastPathComponent }

    static func notebookKind(_ mode: ToolPreview.NotebookMode) -> String {
        switch mode {
        case .replace: return "Notebook"
        case .insert: return "Notebook · new cell"
        case .delete: return "Notebook · delete cell"
        }
    }

    /// The plan below its title: the first heading is the card's title.
    static func planBody(_ lines: [PlanText.Line]) -> [PlanText.Line] {
        guard let first = lines.firstIndex(where: { if case .heading = $0.kind { return true } else { return false } }),
              lines[..<first].allSatisfy({ $0.kind == .blank }) else { return lines }
        return Array(lines[(first + 1)...].drop(while: { $0.kind == .blank }))
    }

    /// `mcp__github__create_issue` → `create_issue`.
    static func shortName(_ tool: String) -> String {
        let rest = tool.components(separatedBy: "__").dropFirst(2).joined(separator: "__")
        return rest.isEmpty ? tool : rest
    }
}

/// The file's full path, home as ~, at the top of its block.
private struct PathLine: View {
    let path: String

    var body: some View {
        Text(verbatim: (path as NSString).abbreviatingWithTildeInPath)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(Theme.muted)
            .lineLimit(2)
            .truncationMode(.head)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }
}

/// One line of an edit: its sign, a tinted row, and the changed words marked.
private struct DiffRow: View {
    let line: WordDiff.Line
    /// The file's language, for code colors under the changed words' marks.
    let language: Syntax.Language?

    var body: some View {
        let removed = line.kind == .removed
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: removed ? "−" : "+").foregroundColor(removed ? Theme.minus : Theme.plus)
            Text(marked(removed ? Theme.removedMark : Theme.addedMark))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(removed ? Theme.removedRow : Theme.addedRow)
    }

    private func marked(_ mark: Color) -> AttributedString {
        // Each character's role, from the whole line (the pieces add up to it).
        var roles: [Syntax.Role?] = []
        if let language {
            let text = line.segments.map(\.text).joined()
            for piece in Syntax.highlight(line: Substring(text), as: language) {
                roles += Array(repeating: piece.role, count: piece.text.count)
            }
        }
        var out = AttributedString()
        var index = 0
        for segment in line.segments {
            guard !segment.text.isEmpty else {
                out += AttributedString(" ")
                continue
            }
            // Runs of characters that share a role, marked as their segment.
            var run = ""
            var runRole: Syntax.Role?
            func flush() {
                guard !run.isEmpty else { return }
                var piece = AttributedString(run)
                if let runRole { piece.foregroundColor = Theme.code(runRole) }
                if segment.changed { piece.backgroundColor = mark }
                out += piece
                run = ""
            }
            for character in segment.text {
                let role = index < roles.count ? roles[index] : nil
                if role != runRole { flush(); runRole = role }
                run.append(character)
                index += 1
            }
            flush()
        }
        return out.characters.isEmpty ? AttributedString(" ") : out
    }
}

/// A file's text with dim line numbers.
private struct NumberedLines: View {
    let lines: [Substring]
    let total: Int
    /// The file's language, if Yaap highlights it.
    var language: Syntax.Language? = nil

    var body: some View {
        let width = CGFloat(String(total).count) * 7.5
        let colored = language.map { Syntax.highlight(lines, as: $0) }
        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: "\(index + 1)").foregroundColor(Theme.muted).frame(width: width, alignment: .trailing)
                if let colored {
                    Text(Highlight.code(colored[index]))
                } else {
                    Text(verbatim: line.isEmpty ? " " : String(line))
                }
            }
            .padding(.horizontal, 12)
        }
    }
}

/// A plan: headings in semibold, lists as lists, code in mono.
private struct PlanBlock: View {
    let lines: [PlanText.Line]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.blockRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                switch line.kind {
                case .heading:
                    Text(text(line.pieces))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 2)
                        .accessibilityAddTraits(.isHeader)
                case .item(let marker, let depth):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: marker).foregroundStyle(Theme.muted).monospacedDigit()
                        Text(text(line.pieces))
                    }
                    .padding(.leading, CGFloat(depth) * 14)
                    // One line for VoiceOver: "1. Create the README", not "1." then the rest.
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isStaticText)
                case .text:
                    Text(text(line.pieces))
                case .blank:
                    Color.clear.frame(height: 3)
                }
            }
        }
        .font(Theme.body)
        .foregroundStyle(Theme.sub)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(shape.fill(Theme.code))
        .overlay(shape.strokeBorder(Theme.edge, lineWidth: 0.5))
        .clipShape(shape)
    }

    private func text(_ pieces: [PlanText.Piece]) -> AttributedString {
        var out = AttributedString()
        for piece in pieces {
            var run = AttributedString(piece.text)
            if piece.isCode {
                run.font = Theme.monoSmall
                run.foregroundColor = Theme.codeInk
            }
            out += run
        }
        return out
    }
}

/// A URL with its host standing out: that's what you're trusting.
private struct URLText: View {
    let url: String

    var body: some View {
        if let host = URLComponents(string: url)?.host, !host.isEmpty, let range = url.range(of: host) {
            Text(verbatim: String(url[..<range.lowerBound])).foregroundColor(Theme.muted)
                + Text(verbatim: host).foregroundColor(Theme.codeInk).fontWeight(.semibold)
                + Text(verbatim: String(url[range.upperBound...])).foregroundColor(Theme.codeInk)
        } else {
            Text(verbatim: url)
        }
    }
}

// MARK: - Question: one at a time

private struct QuestionCard: View {
    let card: Card
    let store: CardStore
    let state: PanelState
    let armed: Bool
    @State private var drafts: [AnswerDraft]
    @State private var step = 0
    @State private var autoAdvance: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(card: Card, store: CardStore, state: PanelState, armed: Bool) {
        self.card = card
        self.store = store
        self.state = state
        self.armed = armed
        _drafts = State(initialValue: card.questions.map { AnswerDraft(multiSelect: $0.multiSelect) })
    }

    private var count: Int { card.questions.count }
    /// The review comes after the last question, when there are several.
    private var last: Int { count > 1 ? count : 0 }
    private var reviewing: Bool { count > 1 && step == count }
    private var answers: JSON.Object? { Answers.build(card.questions, drafts) }
    private var ready: Bool {
        if count == 1 || reviewing { return answers != nil }
        return drafts[step].answer(to: card.questions[step]) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Every step in one place: the card keeps the tallest one's height,
            // so the window never jumps between questions.
            ZStack(alignment: .topLeading) {
                ForEach(Array(card.questions.enumerated()), id: \.offset) { index, question in
                    QuestionStep(question: question, index: index, count: count, draft: $drafts[index], keysShown: state.isKey) { label in
                        pick(index, label, viaKey: false)
                    }
                    .modifier(StepVisibility(index: index, step: step, slides: !reduceMotion))
                }
                if count > 1 {
                    ReviewStep(questions: card.questions, drafts: drafts) { index in go(to: index, viaKey: false) }
                        .modifier(StepVisibility(index: count, step: step, slides: !reduceMotion))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)

            Footer {
                AnswerInButton(card: card, store: store, keysShown: state.showsKeys)
                    .disabled(!armed)
                Spacer(minLength: 8)
                if count > 1 {
                    Button("Back") { go(to: step - 1, viaKey: Self.byKey) }
                        .buttonStyle(PanelButtonStyle(kind: .secondary))
                        .keyChip("←", shown: state.showsKeys)
                        .opacity(step == 0 ? 0 : 1)
                        .disabled(step == 0)
                        .help("←")
                }
                Button {
                    primary()
                } label: {
                    if count > 1 {
                        SwapLabel(first: "Next", second: "Send", showSecond: reviewing)
                    } else {
                        Text("Send")
                    }
                }
                .buttonStyle(PanelButtonStyle(kind: .primary, minWidth: 88))
                .keyChip("↩", shown: state.showsKeys)
                .keyboardShortcut(.defaultAction)
                .disabled(!armed || !ready)
                .help("Return")
            }
        }
        .onChange(of: state.key) { _, key in
            guard let key else { return }
            switch key.kind {
            case .number(let n):
                guard !reviewing, n >= 1, n <= card.questions[step].options.count else { return }
                pick(step, card.questions[step].options[n - 1].label, viaKey: true)
            case .back:
                go(to: step - 1, viaKey: true)
            }
        }
    }

    /// Whether the action now running came from the keyboard: keys act at
    /// once, with no motion.
    private static var byKey: Bool { NSApp.currentEvent?.type == .keyDown }

    private func pick(_ index: Int, _ label: String, viaKey: Bool) {
        guard index == step else { return }
        if viaKey {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { drafts[index].pick(label) }
        } else {
            drafts[index].pick(label)
        }
        // A single choice moves on by itself, a beat later so you see it land.
        guard !card.questions[index].multiSelect, count > 1 else { return }
        autoAdvance?.cancel()
        autoAdvance = Task {
            if !viaKey { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            go(to: index + 1, viaKey: viaKey)
        }
    }

    private func go(to target: Int, viaKey: Bool) {
        autoAdvance?.cancel()
        guard target >= 0, target <= last, target != step else { return }
        if viaKey {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { step = target }
        } else {
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : Theme.step) { step = target }
        }
    }

    private func primary() {
        guard armed, ready else { return }
        if count > 1 && !reviewing {
            go(to: step + 1, viaKey: Self.byKey)
        } else if let answers {
            store.decide(card.id, .answer(answers))
        }
    }
}

/// Shows only the current step. The others keep their place (so the card is
/// as tall as the tallest), sit 16 pt to the side they're on, and take no
/// clicks.
private struct StepVisibility: ViewModifier {
    let index: Int
    let step: Int
    let slides: Bool

    func body(content: Content) -> some View {
        let current = index == step
        content
            .opacity(current ? 1 : 0)
            .offset(x: current || !slides ? 0 : (index > step ? 16 : -16))
            .allowsHitTesting(current)
            .accessibilityHidden(!current)
    }
}

/// The progress at the right of the label line: done, now, to come.
private struct Segments: View {
    let count: Int
    let now: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(index < now ? Theme.accent : index == now ? Theme.accentHalf : Theme.track)
                    .frame(width: 18, height: 3)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct QuestionStep: View {
    let question: Question
    let index: Int
    let count: Int
    @Binding var draft: AnswerDraft
    let keysShown: Bool
    let onPick: (String) -> Void

    var body: some View {
        let label = (count > 1 ? "Question \(index + 1) of \(count)" : "Question") + (question.multiSelect ? " · choose any" : "")
        VStack(alignment: .leading, spacing: 10) {
            KindTitle(kind: label, title: question.text) {
                if count > 1 { Segments(count: count, now: index) }
            }
            BorderedList {
                ForEach(Array(question.options.enumerated()), id: \.offset) { position, option in
                    if position > 0 { RowDivider() }
                    let picked = draft.isPicked(option.label)
                    Button { onPick(option.label) } label: {
                        HStack(spacing: 10) {
                            ChoiceMark(selected: picked, multiple: question.multiSelect)
                            (Text(verbatim: option.label).fontWeight(picked ? .semibold : .regular).foregroundColor(Theme.ink)
                                + Text(verbatim: option.description.isEmpty ? "" : "  " + option.description)
                                .font(Theme.label).foregroundColor(Theme.muted))
                                .font(Theme.body)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if position < 9 { KeyHint(key: "\(position + 1)", active: keysShown) }
                        }
                    }
                    .buttonStyle(ListRowStyle(selected: picked))
                    .accessibilityLabel(option.description.isEmpty ? option.label : "\(option.label), \(option.description)")
                    // Several answers: checkboxes; one: a choice that's selected or not.
                    .accessibilityAddTraits(question.multiSelect ? (picked ? [.isToggle, .isSelected] : .isToggle) : (picked ? .isSelected : []))
                }
                RowDivider()
                OtherRow(draft: $draft)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(count > 1 ? "Question \(index + 1) of \(count)" : "Question")
    }
}

/// "Other": your own words, picked by typing.
private struct OtherRow: View {
    @Binding var draft: AnswerDraft

    private var picked: Bool {
        draft.multiSelect ? !draft.other.trimmingCharacters(in: .whitespaces).isEmpty : draft.otherPicked
    }

    var body: some View {
        HStack(spacing: 10) {
            if draft.multiSelect {
                // Ticked by typing.
                ChoiceMark(selected: picked, multiple: true)
            } else {
                Button { draft.pickOther() } label: { ChoiceMark(selected: picked, multiple: false) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Other")
            }
            TextField("Other answer", text: $draft.other)
                .textFieldStyle(.plain)
                .font(Theme.body)
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(picked ? Theme.selected : .clear)
        .animation(Theme.change, value: picked)
    }
}

/// After the last question: each answer, a click to go back to it, and Send.
private struct ReviewStep: View {
    let questions: [Question]
    let drafts: [AnswerDraft]
    let onChange: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KindTitle(kind: "Review", title: "Send these answers to Claude?") {
                Segments(count: questions.count, now: questions.count)
            }
            BorderedList {
                ForEach(Array(questions.enumerated()), id: \.offset) { index, question in
                    if index > 0 { RowDivider() }
                    Button { onChange(index) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(verbatim: question.header.isEmpty ? "\(index + 1)" : question.header)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .frame(width: 76, alignment: .leading)
                            Text(verbatim: drafts[index].answer(to: question) ?? "Not answered")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("Change").font(.system(size: 12)).foregroundStyle(Theme.muted).underline()
                        }
                    }
                    .buttonStyle(ListRowStyle(selected: false))
                    .accessibilityLabel("\(question.text): \(drafts[index].answer(to: question) ?? "not answered"). Change")
                }
            }
        }
    }
}

// MARK: - Moving

/// Under the whole panel: a press anywhere that isn't a control goes to
/// PanelController, which throws the panel on a drag and gives it the
/// keyboard on a click (design/README.md, "Where the panel sits").
struct DragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ view: NSView, context: Context) {}

    final class DragView: NSView {
        /// Yaap moves the window itself, to know how fast you threw it.
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        /// A drag must not take the keyboard from the app you're typing in;
        /// a click gives it to the panel (PanelController).
        override var needsPanelToBecomeKey: Bool { false }
        override func mouseDown(with event: NSEvent) {
            (window as? FloatingPanel)?.onPress?(event)
        }
    }
}

/// A tucked panel's tab against the screen's edge: ツ and the number
/// waiting. A click or a pull brings the panel back (PanelController).
private struct TuckTab: View {
    let edge: PanelEdge
    let count: Int
    let onOpen: () -> Void

    var body: some View {
        // Rounded on the screen's side, square against its edge.
        let inner: CGFloat = 9
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: edge == .right ? inner : 0,
            bottomLeadingRadius: edge == .right ? inner : 0,
            bottomTrailingRadius: edge == .left ? inner : 0,
            topTrailingRadius: edge == .left ? inner : 0,
            style: .continuous
        )
        VStack(spacing: 6) {
            Image("MenuBarIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 13, height: 13)
                .foregroundStyle(Theme.accent)
            Text(verbatim: "\(count)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(Theme.ink)
                .animation(Theme.change, value: count)
        }
        .frame(width: PanelPlacement.tabWidth, height: PanelPlacement.tabHeight)
        .background(shape.fill(Theme.surface))
        .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "Yaap, 1 waiting" : "Yaap, \(count) waiting")
        .accessibilityHint("Brings the panel back")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
    }
}
