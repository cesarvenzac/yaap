import Foundation
import Testing
@testable import YaapCore

/// What VoiceOver says for a card (design/README.md, Accessibility), from the
/// recorded requests.
@Suite("Card speech")
struct CardSpeechTests {
    func fixture(_ name: String) throws -> JSON {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("protocol/fixtures/\(name)")
        return try JSON.parse(Array(try Data(contentsOf: url)))
    }

    func said(_ name: String, kind: RequestKind = .permission, branch: String? = "main", app: String? = "iTerm") throws -> String {
        let hook = try fixture(name)
        return CardSpeech.summary(kind: kind, project: "demo", branch: branch, app: app,
                                  preview: ToolPreview(hook: hook), questions: Question.all(in: hook))
    }

    @Test("who is asking, then what, as the design says it")
    func whoThenWhat() throws {
        #expect(try said("permission-request.bash.json")
            == "Permission request from demo on branch main, in iTerm: Bash command, create empty file made-by-yaap.txt. touch made-by-yaap.txt")
        // Without a branch or an app, those parts are left out.
        #expect(try said("permission-request.bash.json", branch: nil, app: nil)
            == "Permission request from demo: Bash command, create empty file made-by-yaap.txt. touch made-by-yaap.txt")
    }

    @Test("each kind in words")
    func kinds() throws {
        let prefix = "Permission request from demo on branch main, in iTerm: "
        #expect(try said("permission-request.edit.json") == prefix + "Edit notes.txt, 1 line added, 1 removed")
        #expect(try said("permission-request.write.json") == prefix + "Write notes.txt, 3 lines")
        #expect(try said("permission-request.notebook-edit.json") == prefix + "Notebook demo.ipynb, cell-1")
        #expect(try said("permission-request.read.json") == prefix + "Read /etc/hosts")
        #expect(try said("permission-request.web-search.json") == prefix + "Web search, weather in Paris today")
        #expect(try said("permission-request.exit-plan-mode.json") == prefix + "Plan, Add README.md to demo")
        #expect(CardSpeech.wanted(.fetch(url: "https://example.com/a")) == "Fetch https://example.com/a")
        #expect(CardSpeech.wanted(.tool(name: "mcp__github__create_issue", mcpServer: "github", input: "{}")) == "github tool, create_issue")
        #expect(CardSpeech.wanted(.tool(name: "Grep", mcpServer: nil, input: "{}")) == "Tool, Grep")
        #expect(CardSpeech.wanted(.command("ls", description: nil)) == "Bash command. ls")
        #expect(CardSpeech.wanted(.notebook(file: "/a.ipynb", cell: nil, source: "", mode: .insert)) == "Notebook a.ipynb, new cell")
    }

    @Test("a question says the question")
    func questions() throws {
        #expect(try said("permission-request.ask-user-question.json", kind: .question)
            == "Question from demo on branch main, in iTerm: Which colour do you like?")
        let two: JSON = ["tool_name": "AskUserQuestion", "tool_input": ["questions": [
            ["question": "First?", "header": "A", "multiSelect": false, "options": [["label": "x", "description": ""]]],
            ["question": "Second?", "header": "B", "multiSelect": false, "options": [["label": "y", "description": ""]]],
        ]]]
        #expect(CardSpeech.asked(Question.all(in: two)) == "2 questions. First: First?")
    }

    @Test("Claude's description follows a comma")
    func descriptions() {
        #expect(CardSpeech.midSentence("Run the tests.") == "run the tests")
        #expect(CardSpeech.midSentence("API docs") == "API docs")
        #expect(CardSpeech.midSentence("  ") == nil)
        #expect(CardSpeech.midSentence(nil) == nil)
    }
}
