import Foundation

/// Whether this build of Yaap can update itself (design/README.md, "Updates").
/// Kept apart from Sparkle so the tests can check it.
enum UpdateSettings {
    /// A build updates itself only with an `https` feed and the public half
    /// of the maintainer's signing key in its Info.plist. A development build
    /// has no key (`SPARKLE_PUBLIC_KEY` is empty), so it never goes online.
    static func isConfigured(_ info: [String: Any]) -> Bool {
        let key = (info["SUPublicEDKey"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let feed = info["SUFeedURL"] as? String ?? ""
        return !key.isEmpty && !key.hasPrefix("$(") && feed.hasPrefix("https://")
    }
}
