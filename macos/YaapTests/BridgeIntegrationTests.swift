import Darwin
import Foundation
import Testing
import YaapCore

/// The app's SocketServer and CardStore with the real yaap-bridge: what
/// Claude Code would print after each kind of answer (macos/README.md,
/// "Done when", item 2).
@MainActor
@Suite("Bridge ↔ app", .serialized)
struct BridgeIntegrationTests {
    /// The recorded Bash request, with an "always allow" suggestion added in
    /// front of the two Claude really sent (which Yaap doesn't offer).
    func permissionHook() throws -> JSON {
        var hook = try fixture("permission-request.bash.json").object!
        var suggestions = hook["permission_suggestions"]?.array ?? []
        suggestions.insert(addRule, at: 0)
        hook["permission_suggestions"] = .array(suggestions)
        return .object(hook)
    }

    let addRule: JSON = ["type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "touch made-by-yaap.txt"]],
                         "behavior": "allow", "destination": "localSettings"]

    let questionHook: JSON = [
        "session_id": "s1", "cwd": "/Users/you/demo", "hook_event_name": "PermissionRequest", "tool_name": "AskUserQuestion",
        "tool_input": ["questions": [
            ["question": "Favourite colour?", "header": "Colour", "multiSelect": false,
             "options": [["label": "Red", "description": ""], ["label": "Green", "description": ""]]],
            ["question": "Which fruits?", "header": "Fruit", "multiSelect": true,
             "options": [["label": "Apple", "description": ""], ["label": "Banana", "description": ""], ["label": "Cherry", "description": ""]]],
        ]],
    ]

    // MARK: Answers from the panel

    @Test func allow() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        let card = try #require(h.store.front)
        #expect(card.kind == .permission)
        #expect(card.request.project == "demo")
        #expect(card.preview == .command("touch made-by-yaap.txt", description: "Create empty file made-by-yaap.txt"))
        #expect(h.store.decide(card.id, .allow()))
        let result = try await run.result()
        #expect(result.status == 0)
        #expect(result.json == ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": ["behavior": "allow"]]])
        #expect(h.store.cards.isEmpty)
    }

    @Test func deny() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        #expect(h.store.decide(h.store.front!.id, .deny()))
        let result = try await run.result()
        #expect(result.json?["hookSpecificOutput"]["decision"] == ["behavior": "deny", "message": "Denied in Yaap."])
    }

    @Test("always allow sends Claude's own rule back, and only that")
    func alwaysAllow() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        let card = try #require(h.store.front)
        // Only the addRules suggestion is offered, worded as in the vectors.
        #expect(card.alwaysAllow.map(\.text) == ["Always allow `touch made-by-yaap.txt` in this project (just you)"])
        // A rule Claude didn't suggest is refused before it reaches the bridge.
        let invented: JSON = ["type": "addRules", "rules": [["toolName": "Bash"]], "behavior": "allow", "destination": "userSettings"]
        #expect(!h.store.decide(card.id, .allow(updatedPermissions: [invented])))
        #expect(h.store.cards.count == 1)

        #expect(h.store.decide(card.id, .allow(updatedPermissions: [card.alwaysAllow[0].suggestion])))
        let result = try await run.result()
        #expect(result.json?["hookSpecificOutput"]["decision"] == ["behavior": "allow", "updatedPermissions": [addRule]])
    }

    @Test func answerAQuestion() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", questionHook)
        try await h.waitForCards(1)
        let card = try #require(h.store.front)
        #expect(card.kind == .question)
        #expect(card.questions.map(\.text) == ["Favourite colour?", "Which fruits?"])

        var colour = AnswerDraft(multiSelect: false)
        var fruit = AnswerDraft(multiSelect: true)
        colour.pick("Green")
        fruit.pick("Cherry")
        fruit.pick("Apple")
        let answers = try #require(Answers.build(card.questions, [colour, fruit]))
        #expect(!h.store.decide(card.id, .allow()), "a question can't be allowed, only answered")
        #expect(h.store.decide(card.id, .answer(answers)))

        let output = try #require(try await run.result().json)["hookSpecificOutput"]
        #expect(output["hookEventName"] == "PermissionRequest")
        #expect(output["decision"]["behavior"] == "allow")
        #expect(output["decision"]["updatedInput"]["questions"] == questionHook["tool_input"]["questions"])
        #expect(output["decision"]["updatedInput"]["answers"] == ["Favourite colour?": "Green", "Which fruits?": "Apple, Cherry"])
    }

    @Test("Answer in Claude: the bridge prints nothing, so Claude asks as usual")
    func pass() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        #expect(h.store.decide(h.store.front!.id, .pass))
        let result = try await run.result()
        #expect(result.status == 0)
        #expect(result.stdout == "")
        #expect(result.stderr == "")
        #expect(h.store.cards.isEmpty)
    }

    // MARK: Cards that go away by themselves

    @Test("a Stop in the same session withdraws the card; another session's doesn't")
    func stopWithdraws() async throws {
        let h = try Harness()
        defer { h.stop() }
        let hook = try permissionHook()
        let run = try h.bridge("permission", hook)
        try await h.waitForCards(1)

        var otherStop = try fixture("stop.json").object!
        otherStop["session_id"] = "another-session"
        _ = try await h.bridge("event", .object(otherStop)).result()
        try await Task.sleep(for: .milliseconds(200))
        #expect(h.store.cards.count == 1)
        #expect(!run.isFinished)

        let stop = try await h.bridge("event", try fixture("stop.json")).result()
        #expect(stop.stdout == "", "events never print")
        let result = try await run.result()
        #expect(result.stdout == "")
        #expect(h.store.cards.isEmpty)
    }

    @Test("the same call running (approved in Claude) withdraws it; the next PreToolUse doesn't")
    func sameCallRunning() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)

        _ = try await h.bridge("event", try fixture("pre-tool-use.bash.json")).result()
        try await Task.sleep(for: .milliseconds(200))
        #expect(h.store.cards.count == 1)

        var ran = try fixture("pre-tool-use.bash.json").object!
        ran["hook_event_name"] = "PostToolUse"
        ran["tool_response"] = ["stdout": "", "stderr": ""]
        _ = try await h.bridge("event", .object(ran)).result()
        #expect(try await run.result().stdout == "")
        #expect(h.store.cards.isEmpty)
    }

    @Test("a killed bridge (the hook timed out) removes its card")
    func killedBridge() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        run.kill()
        try await h.waitForCards(0)
    }

    @Test("a session whose claude process has exited loses its cards")
    func claudeExited() async throws {
        let h = try Harness()
        defer { h.stop() }
        let gone = Process()
        gone.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try gone.run()
        gone.waitUntilExit()

        let alive = try h.bridge("permission", try permissionHook(), env: ["CLAUDE_PID": "\(getpid())"])
        try await h.waitForCards(1)
        let ended = try h.bridge("permission", try permissionHook(), env: ["CLAUDE_PID": "\(gone.processIdentifier)"])
        try await h.waitForCards(2)
        #expect(h.store.cards.map(\.request.claudePID) == [getpid(), gone.processIdentifier])

        h.store.withdrawEndedSessions()
        #expect(try await ended.result().stdout == "")
        #expect(h.store.cards.count == 1)
        #expect(!alive.isFinished)
    }

    @Test("quitting the app: waiting bridges exit quietly")
    func quitting() async throws {
        let h = try Harness()
        defer { h.stop() }
        let run = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        h.store.passAll()
        h.server.stop()
        #expect(try await run.result().stdout == "")
        #expect(!FileManager.default.fileExists(atPath: h.socket))
    }

    // MARK: The queue

    @Test("cards queue oldest first, and each one's buttons wait 0.4 s after reaching the front")
    func queueAndArming() async throws {
        let h = try Harness(armDelay: 0.4)
        defer { h.stop() }
        let first = try h.bridge("permission", try permissionHook())
        try await h.waitForCards(1)
        var second = try permissionHook().object!
        second["tool_input"] = ["command": "touch second.txt"]
        let next = try h.bridge("permission", .object(second))
        try await h.waitForCards(2)
        #expect(h.store.cards[1].preview == .command("touch second.txt", description: nil))

        let front = h.store.front!.id
        #expect(!h.store.decide(front, .allow()), "too soon after it appeared")
        #expect(!h.store.decide(h.store.cards[1].id, .allow()), "only the front card")
        try await Task.sleep(for: .milliseconds(450))
        #expect(h.store.decide(front, .deny()))
        #expect(try await first.result().json?["hookSpecificOutput"]["decision"]["behavior"] == "deny")

        // The second card just reached the front: it waits too.
        #expect(!h.store.decide(h.store.front!.id, .allow()))
        try await Task.sleep(for: .milliseconds(450))
        #expect(h.store.decide(h.store.front!.id, .allow()))
        #expect(try await next.result().json?["hookSpecificOutput"]["decision"]["behavior"] == "allow")
    }

    // MARK: Requests that never become cards

    @Test("the Desktop app's own tools go straight back to Claude")
    func hostInternalTool() async throws {
        let h = try Harness()
        defer { h.stop() }
        var hook = try permissionHook().object!
        hook["tool_name"] = "mcp__ccd_session__start_session"
        hook["tool_input"] = ["title": "A task"]
        let result = try await h.bridge("permission", .object(hook)).result()
        #expect(result.stdout == "")
        #expect(h.store.cards.isEmpty)
    }

    @Test("in the terminal and the Desktop app, a question comes from its permission request, and the answer goes back there")
    func questionsComeFromThePermissionRequest() async throws {
        let h = try Harness()
        defer { h.stop() }
        for app in ["cli", "claude-desktop"] {
            let env = ["CLAUDE_CODE_ENTRYPOINT": app]
            // PreToolUse (plugin 0.1.0): Claude waits for it before it takes
            // an answer from its own screen, so it never becomes a card.
            let before = try await h.bridge("question", try fixture("pre-tool-use.ask-user-question.json"), env: env).result()
            #expect(before.stdout == "")
            #expect(h.store.cards.isEmpty)

            // The PermissionRequest that follows (recorded) is a question card.
            let asked = try fixture("permission-request.ask-user-question.json")
            let run = try h.bridge("permission", asked, env: env)
            try await h.waitForCards(1)
            let card = try #require(h.store.front)
            #expect(card.kind == .question)
            #expect(card.alwaysAllow.isEmpty)
            var colour = AnswerDraft(multiSelect: false)
            colour.pick("Teal")
            let answers = try #require(Answers.build(card.questions, [colour]))
            #expect(h.store.decide(card.id, .answer(answers)))

            let output = try #require(try await run.result().json)["hookSpecificOutput"]
            #expect(output["hookEventName"] == "PermissionRequest")
            #expect(output["decision"]["behavior"] == "allow")
            // Exactly the input Claude ran the tool with (recorded).
            #expect(output["decision"]["updatedInput"] == (try fixture("post-tool-use.ask-user-question.json"))["tool_input"])

            // Answer in Claude: nothing printed, Claude's own question screen stays.
            let again = try h.bridge("permission", asked, env: env)
            try await h.waitForCards(1)
            #expect(h.store.decide(h.store.front!.id, .pass))
            #expect(try await again.result().stdout == "")
        }
    }
}

/// Messages the real bridge doesn't send, and the socket itself.
@MainActor
@Suite("Socket server", .serialized)
struct SocketServerTests {
    @Test("folder 0700, socket 0600")
    func permissions() throws {
        let h = try Harness()
        defer { h.stop() }
        let folder = try FileManager.default.attributesOfItem(atPath: h.folder)
        let socket = try FileManager.default.attributesOfItem(atPath: h.socket)
        #expect((folder[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        #expect((socket[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(socket[.type] as? FileAttributeType == .typeSocket)
    }

    @Test("a second app on the same socket is refused; a stale socket is replaced")
    func oneAppAtATime() throws {
        let h = try Harness()
        defer { h.stop() }
        let second = SocketServer(path: h.socket) { _ in }
        #expect(throws: SocketServer.StartError.alreadyRunning) { try second.start() }
        // The refused one must not remove the first one's socket.
        second.stop()
        #expect(FileManager.default.fileExists(atPath: h.socket))

        h.server.stop()
        // Left behind by a crash: a socket file nobody listens on.
        let stale = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            let bytes = Array(h.socket.utf8)
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        _ = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(stale, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        close(stale)
        #expect(FileManager.default.fileExists(atPath: h.socket))
        let fresh = SocketServer(path: h.socket) { _ in }
        try fresh.start()
        #expect(SocketServer.someoneIsListening(at: h.socket))
        fresh.stop()
    }

    @Test("a request in another protocol version gets pass")
    func otherVersion() async throws {
        let h = try Harness()
        defer { h.stop() }
        let client = try RawClient(socket: h.socket)
        defer { client.close() }
        client.send(requestLine(id: "v2", hook: ["session_id": "s1"], sentAt: nowMs(), version: 2))
        // Read off the main actor: the store replies from there.
        let reply = try #require(await Task.detached { client.readLine() }.value)
        #expect(Decision.parse(line: reply, id: "v2") == .pass)
        #expect(try JSON.parse(reply)["action"] == "pass")
        #expect(h.store.cards.isEmpty)
    }

    @Test("garbage is dropped without a reply")
    func garbage() throws {
        let h = try Harness()
        defer { h.stop() }
        let client = try RawClient(socket: h.socket)
        defer { client.close() }
        client.send("this is not json")
        #expect(client.readLine() == nil)
    }

    @Test("an event that arrives just before its request still settles it")
    func eventBeforeRequest() async throws {
        let h = try Harness()
        defer { h.stop() }
        let sentAt = nowMs()
        let event = try RawClient(socket: h.socket)
        event.send(eventLine(hook: ["session_id": "s1", "hook_event_name": "Stop"], sentAt: sentAt + 5))
        event.close()
        try await Task.sleep(for: .milliseconds(100))

        let request = try RawClient(socket: h.socket)
        defer { request.close() }
        request.send(requestLine(id: "late", hook: ["session_id": "s1", "tool_name": "Bash", "tool_input": ["command": "ls"]], sentAt: sentAt))
        // Read off the main actor so the store can handle the request meanwhile.
        let reply = await Task.detached { request.readLine() }.value
        #expect(reply.map { Decision.parse(line: $0, id: "late") } == .pass)
        #expect(h.store.cards.isEmpty)
    }

    @Test("an older event doesn't settle a newer request")
    func olderEvent() async throws {
        let h = try Harness()
        defer { h.stop() }
        let sentAt = nowMs()
        let event = try RawClient(socket: h.socket)
        event.send(eventLine(hook: ["session_id": "s1", "hook_event_name": "Stop"], sentAt: sentAt - 5))
        event.close()
        try await Task.sleep(for: .milliseconds(100))
        let request = try RawClient(socket: h.socket)
        defer { request.close() }
        request.send(requestLine(id: "new", hook: ["session_id": "s1"], sentAt: sentAt))
        try await h.waitForCards(1)
    }
}

@Suite("Bridge link")
struct BridgeInstallerTests {
    @Test func linksReplacesAndReports() throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let support = folder + "/Yaap"
        let link = support + "/bin/yaap-bridge"
        let bridge = bridgePath()
        guard FileManager.default.isExecutableFile(atPath: bridge) else { throw BridgeMissing(path: bridge) }

        #expect(BridgeInstaller.install(bundled: folder + "/nothing-here", link: link) == .notBundled)
        #expect(BridgeInstaller.install(bundled: bridge, link: link) == .linked)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == bridge)
        #expect(BridgeInstaller.install(bundled: bridge, link: link) == .alreadyLinked)
        let mode = try FileManager.default.attributesOfItem(atPath: support + "/bin")[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o700)

        // A link left by an older copy of the app is replaced.
        try FileManager.default.removeItem(atPath: link)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/Applications/Old Yaap.app/Contents/Helpers/yaap-bridge")
        #expect(BridgeInstaller.install(bundled: bridge, link: link) == .linked)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == bridge)

        // The plugin's shim runs it through the link.
        let run = Process()
        run.executableURL = URL(fileURLWithPath: link)
        run.arguments = ["--version"]
        let out = Pipe()
        run.standardOutput = out
        try run.run()
        run.waitUntilExit()
        #expect(String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).hasPrefix("yaap-bridge "))
    }
}
