import AppKit
import SwiftUI
import YaapCore

/// Colors, type and motion for the panel: Graphite (design/README.md). The
/// site's hero panel is the working prototype of the same values.
enum Theme {
    // MARK: Colors (light, dark)

    static let surface = dynamic(0xFFFFFF, 0x1B1B1A)
    /// The "who is asking" band.
    static let strip = dynamic(0xFAFAF9, 0x20201F)
    /// The cards waiting behind the front one.
    static let ghost = dynamic(0xF7F7F6, 0x222221)
    // With Increase Contrast, hairlines become `lineStrong` (design/README.md,
    // Accessibility).
    static let edgeShade = Shade(light: 0x1A1A19, dark: 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.1, contrast: (0xD9D8D4, 0x3B3A37))
    static let hairlineShade = Shade(light: 0x1A1A19, dark: 0xFFFFFF, lightAlpha: 0.2, darkAlpha: 0.12, contrast: (0xD9D8D4, 0x3B3A37))
    static let lineShade = Shade(light: 0xECEBE8, dark: 0x2A2A28, contrast: (0xD9D8D4, 0x3B3A37))
    static let edge = edgeShade.color
    static let hairline = hairlineShade.color
    static let line = lineShade.color
    static let lineStrong = dynamic(0xD9D8D4, 0x3B3A37)
    static let track = dynamic(0xE6E5E2, 0x33322F)
    static let ink = dynamic(0x1A1A19, 0xF5F5F4)
    static let sub = dynamic(0x3F3E3B, 0xD4D3D0)
    static let muted = dynamic(0x6B6A66, 0xA3A29E)
    /// An empty checkbox or radio button's outline.
    static let mark = dynamic(0xA3A29E, 0x6B6A66)
    static let chip = dynamic(0xF2F2F0, 0x262625)
    static let selected = dynamic(0xF4F4F2, 0x252524)
    static let hover = dynamic(0xF7F7F5, 0x222221)
    static let code = dynamic(0xFAFAF9, 0x131312)
    static let codeInk = dynamic(0x1A1A19, 0xE8E7E4)
    static let prompt = dynamic(0x15803D, 0x4ADE80)
    static let plus = dynamic(0x15803D, 0x4ADE80)
    static let minus = dynamic(0xB91C1C, 0xF87171)
    static let removedRow = dynamic(0xFEF3F2, 0xF87171, darkAlpha: 0.1)
    static let removedMark = dynamic(0xFDCDCA, 0xF87171, darkAlpha: 0.3)
    static let addedRow = dynamic(0xF0FBF3, 0x4ADE80, darkAlpha: 0.09)
    static let addedMark = dynamic(0xBDEFCC, 0x4ADE80, darkAlpha: 0.27)
    static let jsonKey = dynamic(0x1D4ED8, 0x8DB4FF)
    static let jsonString = dynamic(0x9A4A0B, 0xF5C27A)
    static let jsonNumber = dynamic(0x7C3AED, 0xC4A1FF)

    /// Code's colors by role: JSON's three, and comments in `muted`.
    static func code(_ role: Syntax.Role) -> Color {
        switch role {
        case .keyword: return jsonKey
        case .string: return jsonString
        case .number: return jsonNumber
        case .comment: return muted
        }
    }

    /// Yaap blue: the one action that matters (Allow, Next, Send), focus and
    /// progress. Fixed rather than the system accent, so the panel looks the
    /// same for everyone.
    static let accent = Color(hex: 0x3573FF)
    static let accentPress = Color(hex: 0x2A63E8)
    static let accentEdge = dynamic(0x2A63E8, 0x4D86FA)
    static let accentHalf = dynamic(0x3573FF, 0x6196FF, lightAlpha: 0.35, darkAlpha: 0.4)
    static let ring = dynamic(0x3573FF, 0x6196FF, lightAlpha: 0.35, darkAlpha: 0.45)

    // MARK: Type

    static let title = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13)
    static let label = Font.system(size: 12.5)
    static let meta = Font.system(size: 11.5)
    static let kind = Font.system(size: 11.5, weight: .medium)
    static let mono = Font.system(size: 12.5, design: .monospaced)
    static let monoSmall = Font.system(size: 11.5, design: .monospaced)

    // MARK: Shape

    static let cornerRadius: CGFloat = 12
    static let blockRadius: CGFloat = 8
    static let listRadius: CGFloat = 9
    static let buttonRadius: CGFloat = 7
    /// How far each waiting card peeks out under the front one.
    static let stackStep: CGFloat = 7

    // MARK: Motion: one curve, short, eased out (design/README.md, Motion)

    static func easeOut(_ duration: Double) -> Animation { .timingCurve(0.23, 1, 0.32, 1, duration: duration) }
    /// A press: buttons scale to 0.97.
    static let press = easeOut(0.12)
    /// Picked, woke up, hover.
    static let change = easeOut(0.16)
    /// The next card takes the front; the queue grows.
    static let enter = easeOut(0.22)
    /// The answered card leaves.
    static let exit = easeOut(0.14)
    /// Next / Back between questions.
    static let step = easeOut(0.2)
    /// Allow ↔ Always allow.
    static let swap = easeOut(0.18)

    // MARK: Helpers

    /// A color that follows the panel's light or dark appearance.
    static func dynamic(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Shade(light: light, dark: dark, lightAlpha: lightAlpha, darkAlpha: darkAlpha).color
    }

    /// A color in light and dark, and, with Increase Contrast, `contrast`'s
    /// light and dark if it has them (design/README.md, Accessibility).
    struct Shade {
        let light: UInt32
        let dark: UInt32
        var lightAlpha: CGFloat = 1
        var darkAlpha: CGFloat = 1
        var contrast: (light: UInt32, dark: UInt32)? = nil

        /// The color for an appearance: what `bestMatch` says it is.
        func resolved(for match: NSAppearance.Name?) -> NSColor {
            let isDark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
            let isHigh = match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
            if isHigh, let contrast { return NSColor(hex: isDark ? contrast.dark : contrast.light) }
            return isDark ? NSColor(hex: dark, alpha: darkAlpha) : NSColor(hex: light, alpha: lightAlpha)
        }

        var color: Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                resolved(for: appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]))
            })
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }
}

// MARK: - Buttons

/// Buttons that look the same whether or not the panel has keyboard focus,
/// and answer a press by shrinking a little. No key glyphs inside: Return is
/// the blue button and Escape is "Answer in …", the platform defaults.
struct PanelButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet }
    var kind: Kind
    /// The primary button keeps one width whatever its label says.
    var minWidth: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        PanelButton(configuration: configuration, kind: kind, minWidth: minWidth)
    }
}

private struct PanelButton: View {
    let configuration: ButtonStyle.Configuration
    let kind: PanelButtonStyle.Kind
    let minWidth: CGFloat?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: kind == .primary ? .semibold : .regular))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, kind == .quiet ? 6 : 16)
            .frame(minWidth: minWidth, minHeight: 30)
            .background(shape.fill(fill))
            .overlay(border)
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            // Asleep (the 0.4 s after a card shows): 0.6 with Increase Contrast.
            .opacity(isEnabled ? 1 : (contrast == .increased ? 0.6 : 0.45))
            .animation(Theme.press, value: configuration.isPressed)
            .animation(Theme.change, value: hovering)
            .animation(Theme.change, value: isEnabled)
            .onHover { hovering = $0 && isEnabled }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous) }

    private var foreground: Color {
        switch kind {
        case .primary: return .white
        case .secondary: return Theme.ink
        case .quiet: return hovering ? Theme.ink : Theme.muted
        }
    }

    private var fill: Color {
        let down = configuration.isPressed || hovering
        switch kind {
        case .primary: return down ? Theme.accentPress : Theme.accent
        case .secondary: return down ? Theme.selected : Theme.surface
        case .quiet: return .clear
        }
    }

    @ViewBuilder private var border: some View {
        switch kind {
        case .primary:
            shape.strokeBorder(Theme.accentEdge, lineWidth: 0.5)
                .overlay(alignment: .top) {
                    // A faint highlight along the top edge.
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                }
        case .secondary:
            shape.strokeBorder(Theme.lineStrong, lineWidth: 1)
        case .quiet:
            EmptyView()
        }
    }
}

/// A key's symbol at the end of an option row. It shows only while the panel
/// has keyboard focus (the keys work only then), and keeps its space when
/// hidden, so focus never shifts anything.
struct KeyHint: View {
    let key: String
    /// The panel has keyboard focus.
    let active: Bool

    var body: some View {
        Text(key)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.muted.opacity(0.6), lineWidth: 0.5))
            .opacity(active ? 1 : 0)
            .animation(Theme.change, value: active)
            .accessibilityHidden(true)
    }
}

/// A key on a button's top-right corner while ⌘ is held (design/README.md,
/// Keys). It sits over the button, so nothing moves, and comes and goes at
/// once.
struct KeyChip: ViewModifier {
    let key: String
    let shown: Bool

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            if shown {
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                glyph
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 17, minHeight: 15)
                    .background(shape.fill(Theme.surface))
                    .overlay(shape.strokeBorder(Theme.lineStrong, lineWidth: 1))
                    .offset(x: 6, y: -7)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transaction { $0.animation = nil }
            }
        }
    }
}

private extension KeyChip {
    /// Return and the arrows as the system draws them in menus; other keys
    /// spelled out.
    @ViewBuilder var glyph: some View {
        switch key {
        case "↩": Image(systemName: "return").font(.system(size: 9, weight: .bold))
        case "←": Image(systemName: "arrow.left").font(.system(size: 9, weight: .bold))
        default: Text(verbatim: key).font(.system(size: 10, weight: .semibold, design: .monospaced))
        }
    }
}

extension View {
    func keyChip(_ key: String, shown: Bool) -> some View {
        modifier(KeyChip(key: key, shown: shown))
    }
}

// MARK: - Choices

/// A radio button (one choice) or checkbox (several): ink when picked, with
/// the dot or tick in the card's color.
struct ChoiceMark: View {
    let selected: Bool
    let multiple: Bool
    @Environment(\.displayScale) private var displayScale

    static let size: CGFloat = 14

    var body: some View {
        // A 1.25 pt line is blurry on a 1x screen: one pixel there.
        let line: CGFloat = displayScale >= 2 ? 1.25 : 1
        ZStack {
            if multiple {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(selected ? Theme.ink : Theme.surface)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Theme.mark, lineWidth: line)
                    .opacity(selected ? 0 : 1)
                Image(systemName: "checkmark")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(Theme.surface)
                    .scaleEffect(selected ? 1 : 0.5)
                    .opacity(selected ? 1 : 0)
            } else {
                Circle().fill(selected ? Theme.ink : Theme.surface)
                Circle().strokeBorder(Theme.mark, lineWidth: line).opacity(selected ? 0 : 1)
                Circle().fill(Theme.surface)
                    .frame(width: 6, height: 6)
                    .scaleEffect(selected ? 1 : 0.5)
                    .opacity(selected ? 1 : 0)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .animation(Theme.change, value: selected)
        .accessibilityHidden(true)
    }
}

/// A row in a bordered list of options or answers: it tints on hover and when
/// picked. Rows don't scale when pressed: they share one list.
struct ListRowStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        ListRow(configuration: configuration, selected: selected)
    }
}

private struct ListRow: View {
    let configuration: ButtonStyle.Configuration
    let selected: Bool
    @State private var hovering = false

    var body: some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(selected ? Theme.selected : configuration.isPressed ? Theme.selected : hovering ? Theme.hover : .clear)
            .contentShape(Rectangle())
            .animation(Theme.change, value: selected)
            .animation(Theme.change, value: hovering)
            .onHover { hovering = $0 }
    }
}

/// A bordered list: rows separated by hairlines.
struct BorderedList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.listRadius, style: .continuous)
        VStack(spacing: 0) { content }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.line, lineWidth: 1))
    }
}

/// The hairline between rows of a BorderedList.
struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }
}

// MARK: - Code blocks

/// The exact thing being approved: monospaced, selectable, following light
/// and dark mode. Long content folds after `foldAfter` lines, with a fade and
/// "Show all N lines"; never a scrollbar inside the card.
struct CodeBlock<Content: View>: View {
    var padded = true
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.blockRadius, style: .continuous)
        content
            .font(Theme.mono)
            .foregroundStyle(Theme.codeInk)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, padded ? 12 : 0)
            .padding(.vertical, padded ? 10 : 9)
            .background(shape.fill(Theme.code))
            .overlay(shape.strokeBorder(Theme.edge, lineWidth: 0.5))
            .clipShape(shape)
    }
}

/// "Show all 24 lines" under a folded block.
struct ShowAllButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Show all \(count) lines")
                .font(Theme.label)
                .foregroundStyle(Theme.muted)
                .underline()
        }
        .buttonStyle(.plain)
    }
}

/// A code block that scrolls: for output that keeps coming (the welcome
/// window's "Run them for me"), never for something you approve.
struct TerminalBlock<Content: View>: View {
    var maxHeight: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.blockRadius, style: .continuous)
        ScrollView(.vertical) {
            content
                .font(Theme.mono)
                .foregroundStyle(Theme.codeInk)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .frame(maxHeight: maxHeight)
        .background(shape.fill(Theme.code))
        .overlay(shape.strokeBorder(Theme.edge, lineWidth: 0.5))
        .clipShape(shape)
    }
}

extension Theme {
    // The welcome window's names for the code colors.
    static var terminal: Color { code }
    static var terminalText: Color { codeInk }
    static var terminalDim: Color { muted }
    static var removed: Color { minus }
}

enum Highlight {
    /// Lines shown before a block folds.
    static let foldAfter = 8
    /// The longest text a block shows even unfolded; past it, a note says how
    /// much is left out. Commands are never cut.
    static let maxLines = 400

    /// Pretty-printed JSON with keys, strings and numbers in color.
    static func json(_ text: String) -> AttributedString {
        var out = AttributedString()
        func add(_ piece: Substring, _ color: Color) {
            var run = AttributedString(piece)
            run.foregroundColor = color
            out += run
        }
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c == "\"" {
                var j = text.index(after: i)
                while j < text.endIndex, text[j] != "\"" {
                    if text[j] == "\\" { j = text.index(after: j) }
                    if j < text.endIndex { j = text.index(after: j) }
                }
                let end = j < text.endIndex ? text.index(after: j) : j
                let isKey = text[end...].first(where: { $0 != " " }) == ":"
                add(text[i..<end], isKey ? Theme.jsonKey : Theme.jsonString)
                i = end
            } else if c == "-" || c.isNumber {
                var j = i
                while j < text.endIndex, text[j].isNumber || "-+.eE".contains(text[j]) { j = text.index(after: j) }
                add(text[i..<j], Theme.jsonNumber)
                i = j
            } else if let word = ["true", "false", "null"].first(where: { text[i...].hasPrefix($0) }) {
                let j = text.index(i, offsetBy: word.count)
                add(text[i..<j], Theme.jsonNumber)
                i = j
            } else {
                var j = text.index(after: i)
                while j < text.endIndex, !"\"-0123456789tfn".contains(text[j]) { j = text.index(after: j) }
                add(text[i..<j], Theme.muted)
                i = j
            }
        }
        return out
    }

    /// A line's highlighted pieces, in their colors.
    static func code(_ pieces: [Syntax.Piece]) -> AttributedString {
        var out = AttributedString()
        for piece in pieces {
            var run = AttributedString(piece.text)
            if let role = piece.role { run.foregroundColor = Theme.code(role) }
            out += run
        }
        return out.characters.isEmpty ? AttributedString(" ") : out
    }

    /// Lines of a text, at most `maxLines`, and how many were left out.
    static func lines(_ text: String) -> (lines: [Substring], hidden: Int) {
        let all = text.split(separator: "\n", omittingEmptySubsequences: false)
        let trimmed = text.hasSuffix("\n") ? Array(all.dropLast()) : all
        return (Array(trimmed.prefix(maxLines)), max(0, trimmed.count - maxLines))
    }
}
