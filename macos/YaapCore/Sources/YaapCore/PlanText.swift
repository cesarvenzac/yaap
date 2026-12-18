import Foundation

/// A plan's Markdown, line by line, as a card shows it (design/README.md):
/// headings in semibold, lists as lists, inline code apart. Nothing else of
/// Markdown is needed: plans are headings, paragraphs and lists.
public enum PlanText {
    public enum Kind: Sendable, Equatable {
        case heading(level: Int)
        /// A list item; `marker` is "•" or its number ("1.").
        case item(marker: String, depth: Int)
        case text
        case blank
    }

    public struct Line: Sendable, Equatable {
        public let kind: Kind
        /// The text, split at backticks: odd pieces are code.
        public let pieces: [Piece]
    }

    public struct Piece: Sendable, Equatable {
        public let text: String
        public let isCode: Bool
    }

    public static func lines(_ plan: String) -> [Line] {
        var out: [Line] = []
        for raw in plan.split(separator: "\n", omittingEmptySubsequences: false) {
            let indent = raw.prefix(while: { $0 == " " || $0 == "\t" }).count
            let text = raw.trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                if out.last?.kind != .blank, !out.isEmpty { out.append(Line(kind: .blank, pieces: [])) }
                continue
            }
            if text.hasPrefix("#") {
                let level = text.prefix(while: { $0 == "#" }).count
                let rest = text.dropFirst(level)
                if rest.isEmpty || rest.first == " " {
                    out.append(Line(kind: .heading(level: level), pieces: pieces(String(rest).trimmingCharacters(in: .whitespaces))))
                    continue
                }
            }
            let depth = indent / 2
            if let first = text.first, "-*+".contains(first), text.dropFirst().first == " " {
                out.append(Line(kind: .item(marker: "•", depth: depth), pieces: pieces(String(text.dropFirst(2)))))
                continue
            }
            let digits = text.prefix(while: { $0.isNumber })
            if !digits.isEmpty, text.dropFirst(digits.count).hasPrefix(". ") {
                out.append(Line(kind: .item(marker: digits + ".", depth: depth), pieces: pieces(String(text.dropFirst(digits.count + 2)))))
                continue
            }
            out.append(Line(kind: .text, pieces: pieces(text)))
        }
        if out.last?.kind == .blank { out.removeLast() }
        return out
    }

    /// `a `b` c` → "a ", code "b", " c". Bold and italic marks are dropped.
    static func pieces(_ text: String) -> [Piece] {
        let parts = text.split(separator: "`", omittingEmptySubsequences: false)
        guard parts.count >= 3 else { return [Piece(text: plain(text), isCode: false)] }
        var out: [Piece] = []
        for (n, part) in parts.enumerated() where !part.isEmpty {
            let isCode = n % 2 == 1 && n < parts.count - (parts.count % 2 == 0 ? 1 : 0)
            out.append(Piece(text: isCode ? String(part) : plain(String(part)), isCode: isCode))
        }
        return out
    }

    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
    }
}
