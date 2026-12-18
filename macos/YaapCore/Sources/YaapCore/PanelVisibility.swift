import Foundation

/// When the panel shows (design/README.md, "When the panel shows").
public enum PanelVisibility {
    /// Whether the front card waits, the panel hidden, because you're in the
    /// app that asked: Claude's own prompt is right in front of you there.
    /// The card keeps its place, the menu bar counts it, and the panel shows
    /// as soon as another app comes to the front.
    ///
    /// By app for now (`askingApp` and `frontmostApp` are bundle IDs); later
    /// by the exact terminal tab or Desktop session. An app Yaap can't name
    /// never holds the panel back, and `showEverywhere` (a setting) turns the
    /// rule off.
    public static func waits(askingApp: String?, frontmostApp: String?, showEverywhere: Bool) -> Bool {
        guard !showEverywhere, let askingApp, let frontmostApp, !askingApp.isEmpty else { return false }
        return askingApp.caseInsensitiveCompare(frontmostApp) == .orderedSame
    }
}
