import Foundation
import Testing

/// design/README.md, "Updates": a build updates itself only with an https
/// feed and the maintainer's public key. Without them (a development build,
/// whose SPARKLE_PUBLIC_KEY is empty), Yaap never goes online.
@Suite("Updates")
struct UpdateSettingsTests {
    let feed = "https://github.com/cesarvenzac/yaap/releases/latest/download/appcast.xml"

    @Test("only a build with the key and an https feed updates itself")
    func configured() {
        #expect(UpdateSettings.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": "pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ="]))
        #expect(!UpdateSettings.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": ""]))
        #expect(!UpdateSettings.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": "  "]))
        #expect(!UpdateSettings.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": "$(SPARKLE_PUBLIC_KEY)"]))
        #expect(!UpdateSettings.isConfigured(["SUFeedURL": feed]))
        #expect(!UpdateSettings.isConfigured(["SUFeedURL": "http://example.com/appcast.xml", "SUPublicEDKey": "key"]))
        #expect(!UpdateSettings.isConfigured([:]))
    }

    @Test("this build has the feed, and the maintainer's update key")
    func thisBuild() throws {
        let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("project.yml")
        let project = try String(contentsOf: plist, encoding: .utf8)
        #expect(project.contains("SUFeedURL: \(feed)"))
        #expect(project.contains("SUEnableSystemProfiling: false"))
        // The update key: an Ed25519 public key, 32 bytes in base64. A
        // garbled one would strand everyone on the version they have.
        let line = try #require(project.split(separator: "\n").first { $0.contains("SPARKLE_PUBLIC_KEY:") })
        let key = line.split(separator: "\"").dropFirst().first.map(String.init) ?? ""
        #expect(Data(base64Encoded: key)?.count == 32, "SPARKLE_PUBLIC_KEY: \(key)")
    }
}
