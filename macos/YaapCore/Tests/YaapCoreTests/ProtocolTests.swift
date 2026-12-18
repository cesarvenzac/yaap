import Testing
import YaapCore

@Suite("Messages")
struct ProtocolTests {
    let questionHook: JSON = [
        "session_id": "s1", "hook_event_name": "PreToolUse", "tool_name": "AskUserQuestion", "tool_use_id": "toolu_1",
        "tool_input": ["questions": [
            ["question": "Favourite colour?", "header": "Colour", "multiSelect": false,
             "options": [["label": "Red", "description": ""], ["label": "Green", "description": "Like grass"]]],
            ["question": "Which fruits?", "header": "Fruit", "multiSelect": true,
             "options": [["label": "Apple", "description": ""], ["label": "Cherry", "description": ""]]],
        ]],
    ]

    @Test func requestsAreRead() throws {
        let line = requestLine(id: "abc", kind: "question", hook: questionHook, sentAt: 1_764_345_600_123,
                               host: ["app": "Claude", "entrypoint": "claude-desktop", "claudePid": 4242])
        let message = try #require(YaapProtocol.parse(line: line))
        guard case .request(let request) = message else {
            Issue.record("not a request: \(message)")
            return
        }
        #expect(request.id == "abc")
        #expect(request.kind == .question)
        #expect(request.sentAt == 1_764_345_600_123)
        #expect(request.hook == questionHook)
        #expect(request.appName == "Claude")
        #expect(request.claudePID == 4242)
        #expect(request.sessionID == "s1")
        #expect(request.project == nil)
    }

    @Test("a request in another protocol version is answered with pass")
    func otherVersions() throws {
        var message = try JSON.parse(requestLine(id: "x", kind: "permission", hook: [:])).object!
        message["v"] = 2
        #expect(YaapProtocol.parse(line: JSON.object(message).serialized()) == .unsupported(id: "x", version: 2))
        message["v"] = nil
        #expect(YaapProtocol.parse(line: JSON.object(message).serialized()) == .unsupported(id: "x", version: .null))
    }

    @Test("garbage, unknown types and unknown kinds are dropped", arguments: [
        "not json", "[1,2]", #"{"type":"hello"}"#, #"{"type":"request","v":1,"id":"a","kind":"approve","hook":{}}"#,
        #"{"type":"request","v":1,"id":"a","hook":{}}"#,
    ])
    func dropped(_ line: String) {
        #expect(YaapProtocol.parse(line: line) == nil)
    }

    @Test func eventsAreRead() throws {
        let line = #"{"type":"event","v":1,"sentAt":5,"hook":{"session_id":"s1","hook_event_name":"Stop"},"host":{"app":"iTerm"},"bridge":"0.1.0"}"#
        #expect(YaapProtocol.parse(line: line + "\n") == .event(Event(
            sentAt: 5, hook: ["session_id": "s1", "hook_event_name": "Stop"], host: ["app": "iTerm"]
        )))
    }

    @Test func decisionMessages() {
        let rule: JSON = ["type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "npm test"]],
                          "behavior": "allow", "destination": "session"]
        #expect(Decision.allow().message(id: "x").serialized() == #"{"type":"decision","id":"x","action":"allow"}"#)
        #expect(Decision.allow(updatedPermissions: [rule]).message(id: "x") ==
            ["type": "decision", "id": "x", "action": "allow", "updatedPermissions": [rule]])
        #expect(Decision.deny().message(id: "x").serialized() == #"{"type":"decision","id":"x","action":"deny"}"#)
        #expect(Decision.deny(message: "Not now").message(id: "x")["message"] == "Not now")
        #expect(Decision.answer(["Q?": "A"]).message(id: "x").serialized() ==
            #"{"type":"decision","id":"x","action":"answer","answers":{"Q?":"A"}}"#)
        #expect(Decision.pass.line(id: "x") == #"{"type":"decision","id":"x","action":"pass"}"# + "\n")
    }

    @Test("decisions round trip through the bridge's parsing rules")
    func decisionRoundTrip() {
        let rule: JSON = ["type": "addRules", "rules": [], "behavior": "allow", "destination": "session"]
        for decision: Decision in [.allow(), .allow(updatedPermissions: [rule]), .deny(), .deny(message: "No"), .answer(["Q?": "A"]), .pass] {
            #expect(Decision.parse(line: decision.line(id: "x"), id: "x") == decision)
        }
    }

    @Test func parseDecisionAcceptsOnlyThisRequest() {
        #expect(Decision.parse(line: #"{"type":"decision","id":"a","action":"allow"}"#, id: "a") == .allow())
        #expect(Decision.parse(line: #"{"type":"decision","id":"b","action":"allow"}"#, id: "a") == .pass)
        #expect(Decision.parse(line: #"{"type":"decision","id":"a","action":"approve"}"#, id: "a") == .pass)
        #expect(Decision.parse(line: #"{"type":"decision","id":"a","action":"answer"}"#, id: "a") == .pass)
        #expect(Decision.parse(line: "not json", id: "a") == .pass)
        #expect(Decision.parse(line: #"{"type":"decision","id":"a","action":"deny","message":"No"}"#, id: "a") == .deny(message: "No"))
    }

    @Test func questionsAreRecognised() {
        #expect(YaapProtocol.isQuestion(questionHook))
        #expect(!YaapProtocol.isQuestion(["tool_name": "Bash", "tool_input": ["command": "ls"]]))
        #expect(!YaapProtocol.isQuestion(["tool_name": "AskUserQuestion", "tool_input": ["questions": []]]))
    }

    @Test func theDesktopAppsOwnToolsAreRecognised() {
        #expect(YaapProtocol.isHostInternalTool(["tool_name": "mcp__ccd_turn__wrap_up"]))
        #expect(YaapProtocol.isHostInternalTool(["tool_name": "mcp__ccd_session__start_session"]))
        #expect(!YaapProtocol.isHostInternalTool(["tool_name": "mcp__github__get_issue"]))
        #expect(!YaapProtocol.isHostInternalTool(["tool_name": "Bash"]))
        #expect(!YaapProtocol.isHostInternalTool([:]))
    }

    @Test("always-allow segments rebuild the exact wording, code kept apart")
    func alwaysAllowSegments() {
        let tricky: JSON = ["type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "echo `date`"], ["toolName": "Read"]],
                            "behavior": "allow", "destination": "session"]
        let segments = AlwaysAllow.segments(tricky)
        #expect(segments == [
            .init("Always allow "), .init("echo `date`", isCode: true), .init(", "), .init("every Read call"), .init(" for this session"),
        ])
        #expect(AlwaysAllow.describe(tricky) == "Always allow `echo `date``, every Read call for this session")
        // An unknown destination leaves no trailing space.
        let bare: JSON = ["type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "ls"]], "destination": "somewhere"]
        #expect(AlwaysAllow.segments(bare) == [.init("Always allow "), .init("ls", isCode: true)])
        #expect(AlwaysAllow.describe(bare) == "Always allow `ls`")
    }

    @Test("Answer in Claude opens the session's app")
    func sessionHost() {
        #expect(SessionHost.bundleID(for: ["entrypoint": "claude-desktop", "bundleId": "com.anthropic.claudefordesktop"]) == "com.anthropic.claudefordesktop")
        #expect(SessionHost.bundleID(for: ["entrypoint": "claude-desktop"]) == "com.anthropic.claudefordesktop")
        #expect(SessionHost.bundleID(for: ["entrypoint": "cli", "bundleId": "com.googlecode.iterm2", "termProgram": "iTerm.app"]) == "com.googlecode.iterm2")
        #expect(SessionHost.bundleID(for: ["entrypoint": "cli", "termProgram": "Apple_Terminal"]) == "com.apple.Terminal")
        #expect(SessionHost.bundleID(for: ["entrypoint": "claude-vscode", "bundleId": "com.todesktop.230313mzl4w4u92"]) == "com.todesktop.230313mzl4w4u92")
        #expect(SessionHost.bundleID(for: ["entrypoint": "claude-vscode"]) == "com.microsoft.VSCode")
        #expect(SessionHost.bundleID(for: ["entrypoint": "cli", "termProgram": "tmux"]) == nil)
        #expect(SessionHost.bundleID(for: [:]) == nil)
    }

    @Test("always-allow wording, as in the Rust tests")
    func alwaysAllowWording() {
        let web: JSON = ["type": "addRules", "rules": [["toolName": "WebFetch", "ruleContent": "domain:example.com"]],
                         "behavior": "allow", "destination": "userSettings"]
        #expect(AlwaysAllow.describe(web) == "Always allow fetching pages from `example.com` in all your projects")
        let two: JSON = ["type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "ls"], ["toolName": "Read"]],
                         "behavior": "deny", "destination": "somewhereNew"]
        #expect(AlwaysAllow.describe(two) == "Always deny `ls`, every Read call")
        #expect(AlwaysAllow.describe(["behavior": "ask", "destination": "session"]) == "Always ask for  for this session")
    }
}

@Suite("Card previews")
struct PreviewTests {
    @Test func bash() {
        #expect(ToolPreview(hook: ["tool_name": "Bash", "tool_input": ["command": "ls -la\n  | wc -l"]]) ==
            .command("ls -la\n  | wc -l", description: nil))
    }

    @Test func edit() {
        let hook: JSON = ["tool_name": "Edit", "tool_input": [
            "file_path": "/Users/you/demo/a.swift", "old_string": "let a = 1", "new_string": "let a = 2", "replace_all": true,
        ]]
        #expect(ToolPreview(hook: hook) == .edit(file: "/Users/you/demo/a.swift", old: "let a = 1", new: "let a = 2", replaceAll: true))
    }

    @Test func write() {
        #expect(ToolPreview(hook: ["tool_name": "Write", "tool_input": ["file_path": "/a.txt", "content": "one\ntwo\n"]]) ==
            .write(file: "/a.txt", content: "one\ntwo\n"))
        #expect(ToolPreview.lineCount("one\ntwo\n") == 2)
        #expect(ToolPreview.lineCount("one\ntwo") == 2)
        #expect(ToolPreview.lineCount("") == 0)
    }

    @Test func webFetch() {
        #expect(ToolPreview(hook: ["tool_name": "WebFetch", "tool_input": ["url": "https://example.com", "prompt": "Summarise"]]) ==
            .fetch(url: "https://example.com"))
    }

    @Test func mcpToolsAndEverythingElse() {
        let mcp = ToolPreview(hook: ["tool_name": "mcp__github__get_issue", "tool_input": ["issue": 7]])
        #expect(mcp == .tool(name: "mcp__github__get_issue", mcpServer: "github", input: "{\n  \"issue\": 7\n}"))
        let named = ToolPreview(hook: ["tool_name": "mcp__x__y", "mcp_server": "Real name", "tool_input": [:]])
        #expect(named == .tool(name: "mcp__x__y", mcpServer: "Real name", input: "{}"))
        #expect(ToolPreview(hook: ["tool_name": "Grep", "tool_input": ["pattern": "a"]]) ==
            .tool(name: "Grep", mcpServer: nil, input: "{\n  \"pattern\": \"a\"\n}"))
        // A Bash call without a command string shows its input instead.
        #expect(ToolPreview(hook: ["tool_name": "Bash", "tool_input": ["cmd": "ls"]]) ==
            .tool(name: "Bash", mcpServer: nil, input: "{\n  \"cmd\": \"ls\"\n}"))
    }
}
