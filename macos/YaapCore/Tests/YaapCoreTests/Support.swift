import Foundation
import YaapCore

/// The repository root, found from this file's path, so the tests read the
/// same protocol/vectors/ and protocol/fixtures/ files as the Rust reference.
let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // YaapCoreTests
    .deletingLastPathComponent() // Tests
    .deletingLastPathComponent() // YaapCore
    .deletingLastPathComponent() // macos
    .deletingLastPathComponent()

func loadJSON(_ relativePath: String) throws -> JSON {
    try JSON.parse(Data(contentsOf: repoRoot.appendingPathComponent(relativePath)))
}

func vectorCases(_ name: String) -> [JSON] {
    // Loaded at test-discovery time for parameterised tests; a missing file
    // gives no cases, which the count checks below catch.
    ((try? loadJSON("protocol/vectors/\(name)"))?["cases"].array) ?? []
}

func fixture(_ name: String) throws -> JSON {
    try loadJSON("protocol/fixtures/\(name)")
}

func fixtureNames() -> [String] {
    let folder = repoRoot.appendingPathComponent("protocol/fixtures")
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return names.filter { $0.hasSuffix(".json") }.sorted()
}

/// A request message as the bridge builds it (`protocol::request` in Rust).
func requestLine(id: String = "r1", kind: String, hook: JSON, sentAt: UInt64 = 10, host: JSON = ["app": "iTerm"]) -> String {
    let message: JSON = [
        "type": "request", "v": 1, "id": .string(id), "kind": .string(kind),
        "sentAt": JSON(sentAt), "hook": hook, "host": host, "bridge": "0.1.0",
    ]
    return message.serialized()
}

/// An event message as the bridge builds it (`protocol::event` in Rust):
/// only the fields the app may see.
func eventLine(hook: JSON, sentAt: UInt64 = 11) -> String {
    let fields = ["session_id", "cwd", "hook_event_name", "permission_mode", "tool_name", "tool_input",
                  "tool_use_id", "notification_type", "source", "reason"]
    var kept = JSON.Object()
    for name in fields where !hook[name].isNull { kept[name] = hook[name] }
    let message: JSON = ["type": "event", "v": 1, "sentAt": JSON(sentAt), "hook": .object(kept), "host": [:], "bridge": "0.1.0"]
    return message.serialized()
}
