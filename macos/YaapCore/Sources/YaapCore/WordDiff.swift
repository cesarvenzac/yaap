import Foundation

/// An edit's lines with the changed words marked, so the change stands out
/// (design/README.md: "the changed words in an edit"). Each removed line is
/// paired with the most similar added line, and the words each doesn't share
/// with the other are marked. The site's prototype (site/site.js) does the
/// same.
public enum WordDiff {
    public struct Segment: Sendable, Equatable {
        public let text: String
        public let changed: Bool

        public init(_ text: String, changed: Bool) {
            self.text = text
            self.changed = changed
        }
    }

    public struct Line: Sendable, Equatable {
        public enum Kind: Sendable { case removed, added }
        public let kind: Kind
        public let segments: [Segment]

        public var text: String { segments.map(\.text).joined() }
    }

    /// Past these, lines are shown without marks: pairing compares every
    /// removed line with every added one, and the panel must stay quick.
    static let maxLinesToPair = 40
    static let maxTokensPerLine = 400

    /// The removed lines, then the added lines, with changed words marked.
    public static func lines(old: String, new: String) -> [Line] {
        let oldLines = split(old), newLines = split(new)
        let pairs = oldLines.count <= maxLinesToPair && newLines.count <= maxLinesToPair ? pair(oldLines, newLines) : [:]
        let back = Dictionary(uniqueKeysWithValues: pairs.map { ($1, $0) })
        let removed = oldLines.enumerated().map { i, line in
            Line(kind: .removed, segments: segments(line, against: pairs[i].map { newLines[$0] }))
        }
        let added = newLines.enumerated().map { j, line in
            Line(kind: .added, segments: segments(line, against: back[j].map { oldLines[$0] }))
        }
        return removed + added
    }

    /// Lines of a text, not counting a final newline.
    static func split(_ text: String) -> [String] {
        if text.isEmpty { return [] }
        var lines = text.components(separatedBy: "\n")
        if text.hasSuffix("\n") { lines.removeLast() }
        return lines
    }

    /// Words, runs of spaces, and single punctuation marks.
    static func tokens(_ line: String) -> [String] {
        enum Class { case space, word, other }
        func kind(_ c: Character) -> Class {
            if c.isWhitespace { return .space }
            if c.isLetter || c.isNumber || c == "_" { return .word }
            return .other
        }
        var out: [String] = []
        var current = ""
        var currentKind: Class?
        for c in line {
            let k = kind(c)
            if k == .other {
                if !current.isEmpty { out.append(current) }
                out.append(String(c))
                current = ""
                currentKind = nil
            } else if k == currentKind {
                current.append(c)
            } else {
                if !current.isEmpty { out.append(current) }
                current = String(c)
                currentKind = k
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// Which tokens of `a` and `b` are common to both (longest common
    /// subsequence), and how many.
    static func common(_ a: [String], _ b: [String]) -> (inA: [Bool], inB: [Bool], length: Int) {
        let n = a.count, m = b.count
        var dp = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }
        var inA = [Bool](repeating: false, count: n), inB = [Bool](repeating: false, count: m)
        var i = 0, j = 0
        while i < n && j < m {
            if a[i] == b[j] {
                inA[i] = true; inB[j] = true; i += 1; j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return (inA, inB, dp[0][0])
    }

    /// 1 for the same words, 0 for none in common, spaces ignored.
    static func similarity(_ a: String, _ b: String) -> Double {
        let ta = tokens(a).filter { !$0.allSatisfy(\.isWhitespace) }
        let tb = tokens(b).filter { !$0.allSatisfy(\.isWhitespace) }
        guard ta.count + tb.count > 0, ta.count <= maxTokensPerLine, tb.count <= maxTokensPerLine else { return 0 }
        return 2 * Double(common(ta, tb).length) / Double(ta.count + tb.count)
    }

    /// Each old line paired with the most similar new line after the last
    /// pair, when they are similar enough (over 0.4).
    static func pair(_ old: [String], _ new: [String]) -> [Int: Int] {
        var pairs: [Int: Int] = [:]
        var from = 0
        for (i, line) in old.enumerated() {
            var best = -1, score = 0.4
            var j = from
            while j < new.count {
                let s = similarity(line, new[j])
                if s > score { score = s; best = j }
                j += 1
            }
            if best >= 0 { pairs[i] = best; from = best + 1 }
        }
        return pairs
    }

    /// A line with the words it doesn't share with `other` marked; no marks
    /// when it has no counterpart. Spaces around a change stay unmarked.
    static func segments(_ line: String, against other: String?) -> [Segment] {
        guard let other else { return [Segment(line, changed: false)] }
        let a = tokens(line)
        let b = tokens(other)
        guard a.count <= maxTokensPerLine, b.count <= maxTokensPerLine else { return [Segment(line, changed: false)] }
        let shared = common(a, b).inA
        var out: [Segment] = []
        var run = ""
        func add(_ text: String, changed: Bool) {
            guard !text.isEmpty else { return }
            if let last = out.last, last.changed == changed {
                out[out.count - 1] = Segment(last.text + text, changed: changed)
            } else {
                out.append(Segment(text, changed: changed))
            }
        }
        func flush() {
            let trimmed = run.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            add(trimmed, changed: true)
            add(String(run.dropFirst(trimmed.count)), changed: false)
            run = ""
        }
        for (k, token) in a.enumerated() {
            let space = token.allSatisfy(\.isWhitespace)
            if shared[k] || (space && run.isEmpty) {
                flush()
                add(token, changed: false)
            } else {
                run += token
            }
        }
        flush()
        return out.isEmpty ? [Segment(line, changed: false)] : out
    }
}
