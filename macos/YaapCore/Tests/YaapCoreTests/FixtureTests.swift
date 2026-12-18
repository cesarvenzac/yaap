import Testing
import YaapCore

/// protocol/fixtures/: real hook payloads recorded from Claude Code, scrubbed.
@Suite("Recorded hook payloads")
struct FixtureTests {
    @Test("every fixture parses and survives a round trip", arguments: fixtureNames())
    func roundTrip(_ name: String) throws {
        let hook = try fixture(name)
        #expect(hook["session_id"].string != nil, "\(name)")
        #expect(hook["hook_event_name"].string != nil, "\(name)")
        #expect(try JSON.parse(hook.serialized()) == hook, "\(name)")
        #expect(try JSON.parse(hook.prettyPrinted()) == hook, "\(name)")
    }

    @Test func fixturesAreThere() {
        #expect(fixtureNames().count >= 5)
    }

    @Test("a recorded permission request becomes a card")
    func permissionRequest() throws {
        let hook = try fixture("permission-request.bash.json")
        let message = try #require(YaapProtocol.parse(line: requestLine(kind: "permission", hook: hook)))
        guard case .request(let request) = message else {
            Issue.record("not a request: \(message)")
            return
        }
        #expect(request.kind == .permission)
        #expect(request.hook == hook)
        #expect(request.project == "demo")
        #expect(request.appName == "iTerm")
        #expect(request.toolName == "Bash")
        #expect(ToolPreview(hook: hook) == .command("touch made-by-yaap.txt", description: "Create empty file made-by-yaap.txt"))
        // Only addDirectories and setMode were suggested: nothing to offer.
        #expect(AlwaysAllow.offered(in: hook).isEmpty)
        #expect(!YaapProtocol.isHostInternalTool(hook))
    }

    @Test("which recorded events withdraw the recorded permission request")
    func eventsAgainstTheRequest() throws {
        let request = try fixture("permission-request.bash.json")
        func settled(_ name: String) throws -> Settled? {
            Cards.settles(requestHook: request, requestSentAt: 10, eventHook: try fixture(name), eventSentAt: 11)
        }
        // The next PreToolUse (even of the same command) never does: with
        // parallel calls it can start while this one still waits.
        #expect(try settled("pre-tool-use.bash.json") == nil)
        #expect(try settled("session-start.json") == nil)
        #expect(try settled("stop.json") == .sessionMovedOn)
        #expect(try settled("session-end.json") == .sessionMovedOn)

        // The same command running settles it, as PostToolUse.
        var ran = try fixture("pre-tool-use.bash.json").object!
        ran["hook_event_name"] = "PostToolUse"
        #expect(Cards.settles(requestHook: request, requestSentAt: 10, eventHook: .object(ran), eventSentAt: 11) == .toolRan)
    }

    @Test("a question's permission request is a question card, withdrawn when it runs")
    func terminalQuestion() throws {
        // The bridge sends a PermissionRequest for AskUserQuestion as kind
        // "question" (card_kind in bridge/src/protocol.rs).
        let hook = try fixture("permission-request.ask-user-question.json")
        let message = try #require(YaapProtocol.parse(line: requestLine(kind: "question", hook: hook)))
        guard case .request(let request) = message else {
            Issue.record("not a request: \(message)")
            return
        }
        #expect(request.kind == .question)
        #expect(YaapProtocol.isQuestion(hook))
        let questions = Question.all(in: hook)
        #expect(questions.map(\.text) == ["Which colour do you like?"])
        #expect(questions.first?.options.map(\.label) == ["Crimson", "Teal", "Amber"])
        // Answered in Claude: the tool runs with the answers added, and no
        // tool_use_id on the request to match.
        let ran = try fixture("post-tool-use.ask-user-question.json")
        #expect(Cards.settles(requestHook: hook, requestSentAt: 10, eventHook: ran, eventSentAt: 11) == .toolRan)
        // A PreToolUse event for the same question is not it running.
        let before = try fixture("pre-tool-use.ask-user-question.json")
        #expect(Cards.settles(requestHook: hook, requestSentAt: 10, eventHook: before, eventSentAt: 11) == nil)
    }

    @Test("a recorded event arrives as an event, with private fields stripped by the bridge")
    func stopEvent() throws {
        let hook = try fixture("stop.json")
        let message = try #require(YaapProtocol.parse(line: eventLine(hook: hook, sentAt: 42)))
        guard case .event(let event) = message else {
            Issue.record("not an event: \(message)")
            return
        }
        #expect(event.sentAt == 42)
        #expect(event.name == "Stop")
        #expect(event.sessionID == hook["session_id"].string)
        #expect(event.hook["last_assistant_message"].isNull)
        #expect(event.hook["transcript_path"].isNull)
    }
}
