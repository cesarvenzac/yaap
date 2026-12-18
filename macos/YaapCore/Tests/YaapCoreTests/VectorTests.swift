import Testing
import YaapCore

/// protocol/vectors/: the cases every implementation must pass. The Rust
/// reference runs the same files in bridge/tests/vectors.rs.
@Suite("Shared test vectors")
struct VectorTests {
    @Test("the vector files load and are not empty")
    func filesLoad() {
        #expect(vectorCases("settles.json").count >= 15)
        #expect(vectorCases("always-allow.json").count >= 4)
    }

    @Test("settles", arguments: vectorCases("settles.json"))
    func settles(_ vector: JSON) throws {
        let name = vector["name"].string ?? "?"
        let requestSentAt = try #require(vector["requestSentAt"].uint64, "\(name)")
        let eventSentAt = try #require(vector["eventSentAt"].uint64, "\(name)")
        let got = Cards.settles(
            requestHook: vector["request"], requestSentAt: requestSentAt,
            eventHook: vector["event"], eventSentAt: eventSentAt
        )
        // null means the card stays.
        #expect(got?.rawValue == vector["settles"].string, "\(name)")
        if let want = vector["settles"].string {
            #expect(Settled(rawValue: want) != nil, "\(name): unknown outcome \(want)")
        }
    }

    @Test("settles through parsed request and event messages", arguments: vectorCases("settles.json"))
    func settlesThroughMessages(_ vector: JSON) throws {
        let name = vector["name"].string ?? "?"
        let request = try #require(YaapProtocol.parse(line: requestLine(
            kind: "permission", hook: vector["request"], sentAt: vector["requestSentAt"].uint64!
        )))
        let event = try #require(YaapProtocol.parse(line: eventLine(hook: vector["event"], sentAt: vector["eventSentAt"].uint64!)))
        guard case .request(let r) = request, case .event(let e) = event else {
            Issue.record("\(name): not a request and an event")
            return
        }
        #expect(Cards.settles(r, by: e)?.rawValue == vector["settles"].string, "\(name)")
    }

    @Test("always allow", arguments: vectorCases("always-allow.json"))
    func alwaysAllow(_ vector: JSON) throws {
        let name = vector["name"].string ?? "?"
        let hook: JSON = ["permission_suggestions": vector["permission_suggestions"]]
        let offered = AlwaysAllow.offered(in: hook)
        let expected = vector["options"].array ?? []
        #expect(offered.count == expected.count, "\(name)")
        for (option, want) in zip(offered, expected) {
            #expect(option.suggestion == want["option"], "\(name)")
            #expect(option.text == want["text"].string, "\(name)")
            // Sent back unchanged: the bridge compares it with Claude's own.
            #expect(try JSON.parse(option.suggestion.serialized()) == want["option"], "\(name)")
        }
    }
}
