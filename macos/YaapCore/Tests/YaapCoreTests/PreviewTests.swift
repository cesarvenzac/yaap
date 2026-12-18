import Foundation
import Testing
@testable import YaapCore

/// The kinds recorded on Nov 29 (CLI 2.1.332), syntax highlighting, plans,
/// and the session's title (design/README.md, "What Claude wants").
@Suite("Kinds, highlighting, plans and titles")
struct KindPreviewTests {
    func fixture(_ name: String) throws -> JSON {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("protocol/fixtures/\(name)")
        return try JSON.parse(Array(try Data(contentsOf: url)))
    }

    @Test("each recorded kind has its own preview")
    func recordedKinds() throws {
        #expect(ToolPreview(hook: try fixture("permission-request.web-search.json")) == .search(query: "weather in Paris today"))
        #expect(ToolPreview(hook: try fixture("permission-request.read.json")) == .read(file: "/etc/hosts"))
        #expect(ToolPreview(hook: try fixture("permission-request.notebook-edit.json"))
            == .notebook(file: "/Users/you/demo/demo.ipynb", cell: "cell-1", source: "print(2)", mode: .replace))
        guard case .plan(let plan) = ToolPreview(hook: try fixture("permission-request.exit-plan-mode.json")) else {
            Issue.record("not a plan")
            return
        }
        #expect(ToolPreview.planTitle(plan) == "Add README.md to demo")
        guard case .edit(let file, _, _, false) = ToolPreview(hook: try fixture("permission-request.edit.json")) else {
            Issue.record("not an edit")
            return
        }
        #expect(file == "/Users/you/demo/notes.txt")
        // A notebook cell can be inserted or deleted too.
        let insert: JSON = ["tool_name": "NotebookEdit", "tool_input": ["notebook_path": "/a.ipynb", "new_source": "x = 1", "edit_mode": "insert"]]
        #expect(ToolPreview(hook: insert) == .notebook(file: "/a.ipynb", cell: nil, source: "x = 1", mode: .insert))
    }

    @Test("a plan's title is its first heading, without Plan:")
    func planTitles() {
        #expect(ToolPreview.planTitle("# Plan: Fix the queue\n\nSteps") == "Fix the queue")
        #expect(ToolPreview.planTitle("Intro\n## Ship 0.9") == "Ship 0.9")
        #expect(ToolPreview.planTitle("No heading at all") == nil)
        #expect(ToolPreview.planTitle("#hashtag\n#") == nil)
    }

    @Test("a plan reads as headings, lists and text, code apart")
    func planLines() throws {
        let lines = PlanText.lines("# Plan\n\n\nIntro with `code` here.\n- one\n  - nested\n2. two **bold**\n")
        #expect(lines.map(\.kind) == [.heading(level: 1), .blank, .text, .item(marker: "•", depth: 0), .item(marker: "•", depth: 1), .item(marker: "2.", depth: 0)])
        #expect(lines[2].pieces == [.init(text: "Intro with ", isCode: false), .init(text: "code", isCode: true), .init(text: " here.", isCode: false)])
        #expect(lines[5].pieces == [.init(text: "two bold", isCode: false)])
        // An unmatched backtick stays text.
        #expect(PlanText.lines("a `b")[0].pieces == [.init(text: "a `b", isCode: false)])
        // The recorded plan: a heading, then sections and a numbered list.
        guard case .plan(let plan) = ToolPreview(hook: try fixture("permission-request.exit-plan-mode.json")) else { return }
        let recorded = PlanText.lines(plan)
        #expect(recorded.first?.kind == .heading(level: 1))
        #expect(recorded.contains { if case .item(marker: "5.", depth: 0) = $0.kind { return true } else { return false } })
    }

    func joined(_ pieces: [Syntax.Piece]) -> String { pieces.map(\.text).joined() }

    func roles(_ pieces: [Syntax.Piece]) -> [String: Syntax.Role] {
        var out: [String: Syntax.Role] = [:]
        for piece in pieces { if let role = piece.role { out[piece.text] = role } }
        return out
    }

    @Test("code is highlighted by its file type, and never changed")
    func highlighting() throws {
        #expect(Syntax.language(forPath: "/a/b.swift")?.name == "Swift")
        #expect(Syntax.language(forPath: "App.TSX")?.name == "JavaScript")
        #expect(Syntax.language(forPath: "demo.ipynb")?.name == "Python")
        #expect(Syntax.language(forPath: "notes.txt") == nil)
        #expect(Syntax.language(forPath: "Makefile") == nil)

        let swift = try #require(Syntax.language(forPath: "a.swift"))
        let line: Substring = "let count = 42 // the answer, \"really\""
        let pieces = Syntax.highlight(line: line, as: swift)
        #expect(joined(pieces) == String(line))
        #expect(roles(pieces)["let"] == .keyword)
        #expect(roles(pieces)["42"] == .number)
        #expect(roles(pieces)["// the answer, \"really\""] == .comment)
        #expect(roles(pieces)["count"] == nil)

        let py = try #require(Syntax.language(forPath: "a.py"))
        let pyPieces = Syntax.highlight(line: "def f(x): return 'it\\'s' if x else None  # done", as: py)
        #expect(roles(pyPieces)["def"] == .keyword)
        #expect(roles(pyPieces)["'it\\'s'"] == .string)
        #expect(roles(pyPieces)["None"] == .number)
        #expect(roles(pyPieces)["# done"] == .comment)

        // A block comment carries to the next lines, and ends there.
        let c = try #require(Syntax.language(forPath: "a.c"))
        let block = Syntax.highlight(["int a; /* one", "two", "end */ return 0;"], as: c)
        #expect(roles(block[0])["/* one"] == .comment)
        #expect(roles(block[1])["two"] == .comment)
        #expect(roles(block[2])["end */"] == .comment)
        #expect(roles(block[2])["return"] == .keyword)

        // JSON keys, YAML keys, SQL in any case, HTML tags.
        let json = Syntax.highlight(line: "  \"name\": \"Yaap\", \"ok\": true", as: try #require(Syntax.language(forPath: "a.json")))
        #expect(roles(json)["\"name\""] == .keyword)
        #expect(roles(json)["\"Yaap\""] == .string)
        #expect(roles(json)["true"] == .number)
        let yaml = Syntax.highlight(line: "  - name: build # ci", as: try #require(Syntax.language(forPath: "ci.yml")))
        #expect(roles(yaml)["name"] == .keyword)
        #expect(roles(yaml)["# ci"] == .comment)
        let sql = Syntax.highlight(line: "SELECT id FROM users WHERE name = 'x'", as: try #require(Syntax.language(forPath: "q.sql")))
        #expect(roles(sql)["SELECT"] == .keyword)
        #expect(roles(sql)["'x'"] == .string)
        let html = Syntax.highlight(line: "<p class=\"note\">Don't stop</p>", as: try #require(Syntax.language(forPath: "a.html")))
        #expect(roles(html)["p"] == .keyword)
        #expect(roles(html)["\"note\""] == .string)
        #expect(joined(html) == "<p class=\"note\">Don't stop</p>")

        // Anything, highlighted, is exactly itself.
        for (path, text) in [("a.rs", "fn main() { let s = \"unterminated"), ("a.sh", "echo \"$HOME\" # x"), ("a.toml", "name = \"yaap\" # n"), ("a.css", "a { color: #fff; } /* c */"), ("a.go", "x := `raw`")] {
            let language = try #require(Syntax.language(forPath: path))
            #expect(joined(Syntax.highlight(line: Substring(text), as: language)) == text, "\(path)")
        }
    }

    @Test("the session's title comes with the request, when there is one")
    func sessionTitle() throws {
        let titled = #"{"type":"request","v":1,"id":"a","kind":"permission","sentAt":1,"hook":{},"host":{},"sessionTitle":"Fix the queue"}"#
        guard case .request(let request) = YaapProtocol.parse(line: titled) else {
            Issue.record("not a request")
            return
        }
        #expect(request.sessionTitle == "Fix the queue")
        for line in [#"{"type":"request","v":1,"id":"a","kind":"permission","sentAt":1,"hook":{},"host":{}}"#,
                     #"{"type":"request","v":1,"id":"a","kind":"permission","sentAt":1,"hook":{},"host":{},"sessionTitle":""}"#] {
            guard case .request(let untitled) = YaapProtocol.parse(line: line) else { continue }
            #expect(untitled.sessionTitle == nil)
        }
    }
}
