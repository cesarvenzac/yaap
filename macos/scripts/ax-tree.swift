// ax-tree.swift: prints the accessibility tree of the running Yaap's windows,
// which is what VoiceOver reads: each element's role, then its title,
// description and value. Show a card first (macos/scripts/demo.sh).
//
//   swift macos/scripts/ax-tree.swift
//
// The terminal it runs in needs Accessibility permission (System Settings ›
// Privacy & Security › Accessibility); without it, it says so and reads
// nothing. SwiftUI builds the tree only for a real accessibility client like
// this one, which is why the tests can't check it (YaapTests/AccessibilityTests).
import AppKit
import ApplicationServices

guard AXIsProcessTrusted() else {
    print("not trusted for Accessibility: nothing read")
    exit(0)
}
guard let yaap = NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.cesarvenzac.Yaap").first else {
    print("Yaap isn't running")
    exit(0)
}
let app = AXUIElementCreateApplication(yaap.processIdentifier)

func attr(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func dump(_ element: AXUIElement, depth: Int) {
    guard depth < 30 else { return }
    let role = attr(element, kAXRoleAttribute) as? String ?? "?"
    let parts = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { attr(element, $0) as? String }.filter { !$0.isEmpty }
    let subrole = attr(element, kAXSubroleAttribute) as? String
    let enabled = (attr(element, kAXEnabledAttribute) as? Bool).map { $0 ? "" : " (disabled)" } ?? ""
    if !parts.isEmpty || role == "AXWindow" || role == "AXButton" || role == "AXCheckBox" {
        print(String(repeating: "  ", count: depth) + role + (subrole.map { "/\($0)" } ?? "") + enabled + ": " + parts.joined(separator: " | "))
    }
    for child in (attr(element, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
        dump(child, depth: depth + 1)
    }
}

for window in (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? [] {
    dump(window, depth: 0)
}
