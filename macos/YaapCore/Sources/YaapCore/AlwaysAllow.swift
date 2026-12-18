import Foundation

/// An "always allow" choice on a permission card: one of Claude's own
/// `addRules` suggestions, and the words the button shows.
public struct AlwaysAllowOption: Sendable, Equatable, Identifiable {
    /// Sent back unchanged as `updatedPermissions`. The bridge drops anything
    /// that isn't in `hook.permission_suggestions`.
    public let suggestion: JSON
    /// The wording, e.g. "Always allow `npm test` for this session".
    public let text: String
    /// The same words in pieces, so a card can show the rules as code
    /// without parsing the text (a command may itself contain backticks).
    public let segments: [AlwaysAllow.Segment]

    public var id: String { suggestion.serialized() }
}

/// Which of Claude's suggestions Yaap offers, and their wording. Reference:
/// `always_allow_options` and `describe_always_allow` in
/// bridge/src/protocol.rs; checked by protocol/vectors/always-allow.json.
public enum AlwaysAllow {
    /// Claude's `addRules` suggestions. Mode switches (`setMode`) are left out:
    /// Phase 0 showed the Desktop app ignores them when they come from a hook.
    public static func options(in hook: JSON) -> [JSON] {
        (hook["permission_suggestions"].array ?? []).filter { $0["type"] == "addRules" }
    }

    /// The options with their wording, in Claude's order.
    public static func offered(in hook: JSON) -> [AlwaysAllowOption] {
        options(in: hook).map { AlwaysAllowOption(suggestion: $0, text: describe($0), segments: segments($0)) }
    }

    /// A piece of the wording: plain words, or a shell command shown as code.
    public struct Segment: Sendable, Equatable {
        public let text: String
        public let isCode: Bool

        public init(_ text: String, isCode: Bool = false) {
            self.text = text
            self.isCode = isCode
        }
    }

    /// Plain words for an option, e.g.
    /// "Always allow `touch test.txt` in this project (just you)".
    public static func describe(_ option: JSON) -> String {
        segments(option).map { $0.isCode ? "`\($0.text)`" : $0.text }.joined()
    }

    /// `describe` in pieces: joined, with backticks around the code, they
    /// are exactly its text.
    public static func segments(_ option: JSON) -> [Segment] {
        let rules = (option["rules"].array ?? []).map { rule in
            ruleWords(tool: rule["toolName"].string ?? "?", content: rule["ruleContent"].string)
        }
        let scope: String
        switch option["destination"].string {
        case "session": scope = "for this session"
        case "localSettings": scope = "in this project (just you)"
        case "projectSettings": scope = "in this project (shared with the team)"
        case "userSettings": scope = "in all your projects"
        default: scope = ""
        }
        let verb: String
        switch option["behavior"].string {
        case "deny": verb = "Always deny"
        case "ask": verb = "Always ask for"
        default: verb = "Always allow"
        }
        var pieces = [Segment(verb + " ")]
        for (n, rule) in rules.enumerated() {
            if n > 0 { pieces.append(Segment(", ")) }
            pieces.append(contentsOf: rule)
        }
        pieces.append(Segment(" " + scope))
        // Rust's trim_end on the whole text: drop trailing whitespace, and
        // pieces left empty.
        while let last = pieces.last, !last.isCode {
            let trimmed = trimEnd(last.text)
            pieces.removeLast()
            if !trimmed.isEmpty {
                pieces.append(Segment(trimmed))
                break
            }
        }
        return pieces.filter { !$0.text.isEmpty || $0.isCode }
    }

    /// One rule in plain words, code apart. Reference: `rule_words` in
    /// bridge/src/protocol.rs.
    static func ruleWords(tool: String, content: String?) -> [Segment] {
        let pathVerb: String? = ["Read": "reading", "Edit": "editing", "Write": "writing"][tool]
        switch (content, pathVerb) {
        case let (command?, _) where tool == "Bash":
            return [Segment(command, isCode: true)]
        case let (rule?, verb?):
            var path = rule.hasPrefix("//") ? "/" + rule.dropFirst(2) : rule
            if path.hasPrefix("./") { path = String(path.dropFirst(2)) }
            if path.hasSuffix("/**"), path.count > 3 {
                return [Segment("\(verb) anything in "), Segment(String(path.dropLast(3)), isCode: true)]
            }
            return [Segment("\(verb) "), Segment(path, isCode: true)]
        case let (rule?, nil) where tool == "WebFetch" && rule.hasPrefix("domain:"):
            return [Segment("fetching pages from "), Segment(String(rule.dropFirst("domain:".count)), isCode: true)]
        case (nil, _) where tool == "WebSearch":
            return [Segment("web searches")]
        case let (rule?, nil):
            return [Segment("\(tool)(\(rule))")]
        case (nil, _):
            return [Segment("every \(tool) call")]
        }
    }

    /// Rust's `trim_end`: drop trailing whitespace only.
    private static func trimEnd(_ text: String) -> String {
        var text = Substring(text)
        while let last = text.last, last.isWhitespace { text.removeLast() }
        return String(text)
    }
}
