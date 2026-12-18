import Foundation

/// Quiet syntax highlighting for code on a card (design/README.md, "What
/// Claude wants"): keywords, strings, numbers and comments, by the file's
/// type. It's color only: the pieces of a line, joined, are exactly the line.
public enum Syntax {
    public enum Role: Sendable, Equatable { case keyword, string, number, comment }

    /// A run of a line's text, and its role if it has one.
    public struct Piece: Sendable, Equatable {
        public let text: String
        public let role: Role?

        public init(_ text: String, _ role: Role? = nil) {
            self.text = text
            self.role = role
        }
    }

    public struct Language: Sendable {
        public let name: String
        let keywords: Set<String>
        /// `true`, `nil`… shown as numbers.
        let literals: Set<String>
        let lineComments: [String]
        let blockComment: (open: String, close: String)?
        let quotes: Set<Character>
        /// SQL: keywords in any case.
        var caseInsensitive = false
        /// JSON: a string before `:` is a key.
        var keysBeforeColon = false
        /// YAML and TOML: the key at the start of a line.
        var lineKeys: Character? = nil
        /// HTML and XML: tag names are keywords; quotes count only in a tag.
        var markup = false
    }

    /// The language of a file, from its extension; nil for plain text.
    public static func language(forPath path: String) -> Language? {
        let ext = (path as NSString).pathExtension.lowercased()
        return byExtension[ext]
    }

    /// The pieces of each line. Block comments carry from one line to the
    /// next; strings end with their line.
    public static func highlight(_ lines: [Substring], as language: Language) -> [[Piece]] {
        var inBlock = false
        return lines.map { pieces(of: $0, language, inBlock: &inBlock) }
    }

    /// One line on its own (a diff's rows come in no particular order).
    public static func highlight(line: Substring, as language: Language) -> [Piece] {
        var inBlock = false
        return pieces(of: line, language, inBlock: &inBlock)
    }

    // MARK: The tokenizer

    private static func pieces(of line: Substring, _ lang: Language, inBlock: inout Bool) -> [Piece] {
        let chars = Array(line)
        var out: [Piece] = []
        var plain = ""
        func flush() {
            if !plain.isEmpty { out.append(Piece(plain)); plain = "" }
        }
        func emit(_ range: Range<Int>, _ role: Role?) {
            let text = String(chars[range])
            if role == nil { plain += text; return }
            flush()
            out.append(Piece(text, role))
        }
        func starts(_ marker: String, at i: Int) -> Bool {
            let m = Array(marker)
            return i + m.count <= chars.count && Array(chars[i..<(i + m.count)]) == m
        }
        func find(_ marker: String, from i: Int) -> Int? {
            var j = i
            while j < chars.count {
                if starts(marker, at: j) { return j }
                j += 1
            }
            return nil
        }

        var i = 0
        if inBlock, let block = lang.blockComment {
            if let end = find(block.close, from: 0) {
                emit(0..<(end + block.close.count), .comment)
                i = end + block.close.count
                inBlock = false
            } else {
                emit(0..<chars.count, .comment)
                return out
            }
        }

        // YAML / TOML: the key at the start of the line.
        if let separator = lang.lineKeys, i == 0 {
            var j = 0
            while j < chars.count, chars[j] == " " || chars[j] == "\t" { j += 1 }
            if j + 1 < chars.count, chars[j] == "-", chars[j + 1] == " " { j += 2 }
            let keyStart = j
            while j < chars.count, chars[j] != separator, chars[j] != "#", chars[j] != "\"", chars[j] != "'" { j += 1 }
            var keyEnd = j
            while keyEnd > keyStart, chars[keyEnd - 1] == " " { keyEnd -= 1 }
            if j < chars.count, chars[j] == separator, keyEnd > keyStart {
                emit(0..<keyStart, nil)
                emit(keyStart..<keyEnd, .keyword)
                i = keyEnd
            }
        }

        var inTag = false
        while i < chars.count {
            let c = chars[i]
            if let block = lang.blockComment, starts(block.open, at: i) {
                if let end = find(block.close, from: i + block.open.count) {
                    emit(i..<(end + block.close.count), .comment)
                    i = end + block.close.count
                } else {
                    emit(i..<chars.count, .comment)
                    inBlock = true
                    i = chars.count
                }
                continue
            }
            if !inTag, lang.lineComments.contains(where: { starts($0, at: i) }) {
                emit(i..<chars.count, .comment)
                break
            }
            if lang.markup {
                if c == "<", i + 1 < chars.count, chars[i + 1].isLetter || chars[i + 1] == "/" || chars[i + 1] == "?" || chars[i + 1] == "!" {
                    var j = i + 1
                    if "/?!".contains(chars[j]) { j += 1 }
                    emit(i..<j, nil)
                    let nameStart = j
                    while j < chars.count, chars[j].isLetter || chars[j].isNumber || "-_:.".contains(chars[j]) { j += 1 }
                    emit(nameStart..<j, .keyword)
                    inTag = true
                    i = j
                    continue
                }
                if c == ">" { inTag = false }
            }
            if lang.quotes.contains(c), !lang.markup || inTag {
                var j = i + 1
                while j < chars.count, chars[j] != c {
                    if chars[j] == "\\" { j += 1 }
                    j += 1
                }
                let end = min(j + 1, chars.count)
                var role: Role = .string
                if lang.keysBeforeColon {
                    var k = end
                    while k < chars.count, chars[k] == " " { k += 1 }
                    if k < chars.count, chars[k] == ":" { role = .keyword }
                }
                emit(i..<end, role)
                i = end
                continue
            }
            if c.isNumber, i == 0 || !isWordChar(chars[i - 1]) {
                var j = i + 1
                while j < chars.count, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" || (chars[j] == "." && j + 1 < chars.count && chars[j + 1].isNumber) { j += 1 }
                emit(i..<j, .number)
                i = j
                continue
            }
            if c.isLetter || c == "_" || c == "$" || c == "@" {
                var j = i + 1
                while j < chars.count, isWordChar(chars[j]) { j += 1 }
                let word = String(chars[i..<j])
                let key = lang.caseInsensitive ? word.lowercased() : word
                if lang.literals.contains(key) {
                    emit(i..<j, .number)
                } else if lang.keywords.contains(key), !lang.markup {
                    emit(i..<j, .keyword)
                } else {
                    emit(i..<j, nil)
                }
                i = j
                continue
            }
            emit(i..<(i + 1), nil)
            i += 1
        }
        flush()
        return out
    }

    private static func isWordChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_" || c == "$"
    }

    // MARK: Languages

    private static func words(_ text: String) -> Set<String> { Set(text.split(separator: " ").map(String.init)) }

    private static let cLike: (lineComments: [String], blockComment: (open: String, close: String)?) = (["//"], ("/*", "*/"))

    static let swift = Language(
        name: "Swift",
        keywords: words("let var func if else guard return for in while repeat switch case default break continue fallthrough struct class enum protocol extension import init deinit self Self super static private public internal fileprivate open final override mutating nonmutating throws rethrows throw try catch do defer where as is async await actor some any typealias associatedtype inout lazy weak unowned subscript get set willSet didSet convenience required indirect nonisolated consuming borrowing"),
        literals: words("true false nil"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\""])
    static let javaScript = Language(
        name: "JavaScript",
        keywords: words("const let var function return if else for while do switch case default break continue class extends new this super import export from as async await yield try catch finally throw typeof instanceof in of delete void static get set interface type enum implements private public protected readonly declare namespace module abstract keyof infer satisfies"),
        literals: words("true false null undefined NaN Infinity"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\"", "'", "`"])
    static let python = Language(
        name: "Python",
        keywords: words("def class return if elif else for while in not and or is import from as with try except finally raise pass break continue lambda yield global nonlocal assert del async await match case self"),
        literals: words("True False None"), lineComments: ["#"], blockComment: nil, quotes: ["\"", "'"])
    static let rust = Language(
        name: "Rust",
        keywords: words("fn let mut const static struct enum trait impl for in if else match loop while return break continue pub use mod crate self Self super where as ref move dyn unsafe async await type extern"),
        literals: words("true false None Some Ok Err"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\""])
    static let go = Language(
        name: "Go",
        keywords: words("func var const type struct interface map chan package import return if else for range switch case default break continue go defer select fallthrough goto"),
        literals: words("true false nil iota"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\"", "'", "`"])
    static let ruby = Language(
        name: "Ruby",
        keywords: words("def class module end if elsif else unless while until for in do return yield begin rescue ensure raise then case when self super require require_relative attr_reader attr_writer attr_accessor private public protected"),
        literals: words("true false nil"), lineComments: ["#"], blockComment: nil, quotes: ["\"", "'"])
    static let javaLike = Language(
        name: "Java",
        keywords: words("class interface enum record extends implements new return if else for while do switch case default break continue try catch finally throw throws import package public private protected static final abstract void this super val var fun object when is in as override data sealed open companion suspend lateinit internal"),
        literals: words("true false null"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\"", "'"])
    static let cFamily = Language(
        name: "C",
        keywords: words("auto break case char const continue default do double else enum extern float for goto if inline int long register return short signed sizeof static struct switch typedef union unsigned void volatile while bool class namespace template typename public private protected virtual override new delete this using include define ifdef ifndef endif pragma import interface implementation end property self super"),
        literals: words("true false NULL nullptr nil YES NO"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\"", "'"])
    static let cSharp = Language(
        name: "C#",
        keywords: words("class interface enum struct record namespace using new return if else for foreach while do switch case default break continue try catch finally throw public private protected internal static readonly const void this base var async await get set override virtual abstract sealed partial in out ref is as"),
        literals: words("true false null"), lineComments: cLike.lineComments, blockComment: cLike.blockComment, quotes: ["\"", "'"])
    static let php = Language(
        name: "PHP",
        keywords: words("function class interface trait return if else elseif foreach for while do switch case default break continue echo new public private protected static use namespace fn match try catch finally throw extends implements"),
        literals: words("true false null"), lineComments: ["//", "#"], blockComment: cLike.blockComment, quotes: ["\"", "'"])
    static let shell = Language(
        name: "Shell",
        keywords: words("if then else elif fi for while until do done case esac in function return local export readonly set unset exit source"),
        literals: words("true false"), lineComments: ["#"], blockComment: nil, quotes: ["\"", "'"])
    static let sql = Language(
        name: "SQL",
        keywords: words("select from where insert into values update set delete create table alter drop index view join left right inner outer full on group by order having limit offset as and or not is in like between distinct union all case when then else end primary key foreign references default unique check begin commit rollback with returning"),
        literals: words("null true false"), lineComments: ["--"], blockComment: cLike.blockComment, quotes: ["'", "\""], caseInsensitive: true)
    static let css = Language(
        name: "CSS",
        keywords: [], literals: [], lineComments: [], blockComment: cLike.blockComment, quotes: ["\"", "'"])
    static let markup = Language(
        name: "HTML", keywords: [], literals: [], lineComments: [], blockComment: ("<!--", "-->"), quotes: ["\"", "'"], markup: true)
    static let json = Language(
        name: "JSON", keywords: [], literals: words("true false null"), lineComments: [], blockComment: nil, quotes: ["\""], keysBeforeColon: true)
    static let yaml = Language(
        name: "YAML", keywords: [], literals: words("true false null yes no"), lineComments: ["#"], blockComment: nil, quotes: ["\"", "'"], lineKeys: ":")
    static let toml = Language(
        name: "TOML", keywords: [], literals: words("true false"), lineComments: ["#"], blockComment: nil, quotes: ["\"", "'"], lineKeys: "=")

    private static let byExtension: [String: Language] = {
        var map: [String: Language] = [:]
        func add(_ language: Language, _ extensions: String) {
            for ext in extensions.split(separator: " ") { map[String(ext)] = language }
        }
        add(swift, "swift")
        add(javaScript, "js mjs cjs jsx ts mts cts tsx")
        add(python, "py pyi ipynb")
        add(rust, "rs")
        add(go, "go")
        add(ruby, "rb")
        add(javaLike, "java kt kts")
        add(cFamily, "c h cpp cc cxx hpp hh m mm")
        add(cSharp, "cs")
        add(php, "php")
        add(shell, "sh bash zsh")
        add(sql, "sql")
        add(css, "css scss")
        add(markup, "html htm xml svg plist")
        add(json, "json")
        add(yaml, "yaml yml")
        add(toml, "toml")
        return map
    }()
}
