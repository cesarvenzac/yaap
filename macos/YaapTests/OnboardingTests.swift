import Foundation
import ServiceManagement
import Testing
import YaapCore

/// The welcome window's pieces: finding `claude`, reading the plugin list,
/// running commands, the test request through the real bridge, and launch at
/// login.
@MainActor
@Suite("Onboarding", .serialized)
struct OnboardingTests {
    @Test func pluginCommands() {
        #expect(Onboarding.pluginCommands.map(Onboarding.display) == [
            "claude plugin marketplace add cesarvenzac/yaap",
            "claude plugin install yaap@yaap --scope user",
        ])
        #expect(Onboarding.pluginCommandLine
            == "claude plugin marketplace add cesarvenzac/yaap && claude plugin install yaap@yaap --scope user")
    }

    // MARK: Finding claude

    @Test func pathBetweenMarkers() {
        #expect(ClaudeCLI.pathBetweenMarkers("Welcome!\n__YAAP_PATH__/a/bin:/usr/bin__YAAP_PATH__\nbye") == "/a/bin:/usr/bin")
        #expect(ClaudeCLI.pathBetweenMarkers("no markers") == nil)
        #expect(ClaudeCLI.pathBetweenMarkers("__YAAP_PATH____YAAP_PATH__") == nil)
    }

    @Test("claude on the shell's PATH wins, in PATH order")
    func findOnPath() throws {
        let files: Set = ["/opt/homebrew/bin/claude", "/home/me/.local/bin/claude"]
        let cli = try #require(ClaudeCLI.find(searchPath: "relative/bin:/opt/homebrew/bin:/home/me/.local/bin",
                                              home: "/home/me", isExecutable: files.contains))
        #expect(cli == ClaudeCLI(path: "/opt/homebrew/bin/claude", onPath: true,
                                 searchPath: "relative/bin:/opt/homebrew/bin:/home/me/.local/bin"))
    }

    @Test("claude in a usual place but not on PATH is found, and its folder added")
    func findOffPath() throws {
        let cli = try #require(ClaudeCLI.find(searchPath: "/usr/bin:/bin", home: "/home/me",
                                              isExecutable: { $0 == "/home/me/.local/bin/claude" }))
        #expect(!cli.onPath)
        #expect(cli.path == "/home/me/.local/bin/claude")
        #expect(cli.searchPath == "/home/me/.local/bin:/usr/bin:/bin")
    }

    @Test func findNothing() {
        #expect(ClaudeCLI.find(searchPath: nil, home: "/home/me", isExecutable: { _ in false }) == nil)
    }

    @Test func abbreviate() {
        #expect(ClaudeCLI.abbreviate("/home/me/.local/bin/claude", home: "/home/me") == "~/.local/bin/claude")
        #expect(ClaudeCLI.abbreviate("/home/meow/claude", home: "/home/me") == "/home/meow/claude")
    }

    @Test("the login shell gives a PATH")
    func loginShellPath() async throws {
        let path = try #require(await ClaudeCLI.loginShellPath())
        #expect(path.split(separator: ":").contains("/usr/bin"))
    }

    @Test func pluginStatus() {
        let installed = #"[{"id":"other@x","enabled":true},{"id":"yaap@yaap","version":"0.1.0","scope":"user","enabled":true}]"#
        #expect(PluginStatus(listJSON: installed) == .installed)
        #expect(PluginStatus(listJSON: #"[{"id":"yaap@yaap","enabled":false}]"#) == .disabled)
        #expect(PluginStatus(listJSON: #"[{"id":"yaap-spike@yaap","enabled":true}]"#) == .notInstalled)
        #expect(PluginStatus(listJSON: "[]") == .notInstalled)
        #expect(PluginStatus(listJSON: "No plugins installed") == .unknown)
        #expect(PluginStatus(listJSON: #"{"id":"yaap@yaap"}"#) == .unknown)
    }

    // MARK: Running commands

    @Test func runCollectsOutputAndStatus() async {
        let ok = await CommandRun.run(executable: "/bin/sh", arguments: ["-c", "echo out; echo err >&2"],
                                      environment: [:], timeout: 10)
        #expect(ok == CommandRun.Result(status: 0, output: "out\nerr\n"))
        let quiet = await CommandRun.run(executable: "/bin/sh", arguments: ["-c", "echo out; echo err >&2; exit 3"],
                                         environment: [:], timeout: 10, mergeErrors: false)
        #expect(quiet == CommandRun.Result(status: 3, output: "out\n"))
    }

    @Test("output arrives as it comes, in order")
    func runStreams() async {
        let pieces = Pieces()
        let result = await CommandRun.run(executable: "/bin/sh", arguments: ["-c", "echo one; sleep 0.2; echo two"],
                                          environment: [:], timeout: 10) { pieces.all.append($0) }
        #expect(result.output == "one\ntwo\n")
        try? await Task.sleep(for: .milliseconds(50)) // the last piece is queued on main
        #expect(pieces.all == ["one\n", "two\n"])
    }

    @Test("stdin is empty, so nothing can wait for input")
    func runHasNoInput() async {
        let result = await CommandRun.run(executable: "/bin/cat", arguments: [], environment: [:], timeout: 5)
        #expect(result == CommandRun.Result(status: 0, output: ""))
    }

    @Test func runTimesOut() async {
        let start = ContinuousClock.now
        let result = await CommandRun.run(executable: "/bin/sleep", arguments: ["10"], environment: [:], timeout: 0.3)
        #expect(result.status == CommandRun.Result.timedOut)
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test("a background child holding the output doesn't keep it waiting")
    func runIgnoresLingeringChildren() async {
        let start = ContinuousClock.now
        let result = await CommandRun.run(executable: "/bin/sh", arguments: ["-c", "sleep 5 & echo hi"],
                                          environment: [:], timeout: 10)
        #expect(result == CommandRun.Result(status: 0, output: "hi\n"))
        #expect(ContinuousClock.now - start < .seconds(3))
    }

    @Test func runReportsWhatCouldNotStart() async {
        let result = await CommandRun.run(executable: "/nonexistent/claude", arguments: [], environment: [:], timeout: 5)
        #expect(result.status == CommandRun.Result.didNotStart)
        #expect(!result.output.isEmpty)
    }

    @Test func plainText() {
        #expect(CommandRun.plainText("\u{1B}[32m✔\u{1B}[0m done\nCloning 10%\rCloning 100%\n") == "✔ done\nCloning 100%\n")
    }

    @Test("the environment for claude is the shell's, without Yaap's own")
    func claudeEnvironment() {
        let cli = ClaudeCLI(path: "/x/claude", onPath: true, searchPath: "/x:/usr/bin")
        let env = cli.environment
        #expect(env["PATH"] == "/x:/usr/bin")
        #expect(env["HOME"] == YaapPaths.home)
        #expect(env["GIT_TERMINAL_PROMPT"] == "0")
        #expect(env.keys.allSatisfy { !$0.hasPrefix("CLAUDE") && !$0.hasPrefix("YAAP") && !$0.hasPrefix("__CF") })
    }

    // MARK: The test request

    @Test func testRequestOutcome() {
        #expect(TestRequest.outcome(bridgeOutput: "") == .passed)
        #expect(TestRequest.outcome(bridgeOutput: #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#) == .allowed)
        #expect(TestRequest.outcome(bridgeOutput: #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"No"}}}"#) == .denied)
        guard case .failed = TestRequest.outcome(bridgeOutput: "oops") else {
            Issue.record("expected a failure")
            return
        }
    }

    @Test("a test request is a card from Yaap, tied to no session", arguments: [
        (Decision.allow(), TestRequest.Outcome.allowed),
        (Decision.deny(), TestRequest.Outcome.denied),
        (Decision.pass, TestRequest.Outcome.passed),
    ])
    func testRequestThroughTheBridge(_ decision: Decision, _ expected: TestRequest.Outcome) async throws {
        let h = try Harness()
        defer { h.stop() }
        let sent = Task { await TestRequest.send(bridge: bridgePath(), socket: h.socket) }
        try await h.waitForCards(1)
        let card = try #require(h.store.front)
        #expect(card.kind == .permission)
        #expect(card.request.project == "Test request")
        #expect(card.request.appName == "Yaap")
        #expect(card.request.claudePID == nil)
        #expect(card.request.hostBundleID == nil)
        #expect(card.preview == .command(TestRequest.command,
                                         description: "A test from Yaap's welcome window. Nothing runs and nothing reaches Claude."))
        #expect(card.alwaysAllow.isEmpty)
        #expect(h.store.decide(card.id, decision))
        #expect(await sent.value == expected)
    }

    @Test("with no app listening, the test says so instead of waiting")
    func testRequestWithoutApp() async {
        let outcome = await TestRequest.send(bridge: bridgePath(), socket: temporaryFolder() + "/none.sock")
        #expect(outcome == .passed)
    }

    @Test func testRequestWithoutBridge() async {
        guard case .failed = await TestRequest.send(bridge: "/nonexistent/yaap-bridge", socket: "/tmp/x.sock") else {
            Issue.record("expected a failure")
            return
        }
    }

    // MARK: Launch at login

    @Test("off by default, and only a click turns it on")
    func loginItem() {
        let service = FakeLoginService()
        let item = LoginItem(service: service)
        #expect(item.state == .off)
        #expect(service.calls.isEmpty)
        item.set(true)
        #expect(service.calls == ["register"])
        #expect(item.state == .on)
        item.set(false)
        #expect(service.calls == ["register", "unregister"])
        #expect(item.state == .off)
    }

    @Test func loginItemNeedsApproval() {
        let service = FakeLoginService()
        service.statusAfterRegister = .requiresApproval
        let item = LoginItem(service: service)
        item.set(true)
        #expect(item.state == .needsApproval)
        #expect(item.isOn)
    }

    @Test func loginItemError() {
        let service = FakeLoginService()
        service.failure = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not allowed"])
        let item = LoginItem(service: service)
        item.set(true)
        #expect(item.state == .off)
        #expect(item.error == "Not allowed")
    }
}

@MainActor
private final class Pieces {
    var all: [String] = []
}

@MainActor
private final class FakeLoginService: LoginService {
    var status: SMAppService.Status = .notRegistered
    var statusAfterRegister: SMAppService.Status = .enabled
    var failure: Error?
    var calls: [String] = []

    func register() throws {
        calls.append("register")
        if let failure { throw failure }
        status = statusAfterRegister
    }

    func unregister() throws {
        calls.append("unregister")
        if let failure { throw failure }
        status = .notRegistered
    }

    func openSettings() {
        calls.append("openSettings")
    }
}
