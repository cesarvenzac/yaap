import Foundation
import Testing
@testable import YaapCore

/// The details the Graphite card shows: an edit's changed words, and the
/// project's git branch.
@Suite("Word diff")
struct WordDiffTests {
    func marks(_ line: WordDiff.Line) -> [String] {
        line.segments.filter(\.changed).map(\.text)
    }

    @Test("a changed number is marked on both sides")
    func changedNumber() {
        let lines = WordDiff.lines(old: "  const retries = 1", new: "  const retries = 3")
        #expect(lines.count == 2)
        #expect(lines[0].kind == .removed)
        #expect(marks(lines[0]) == ["1"])
        #expect(marks(lines[1]) == ["3"])
        #expect(lines[0].text == "  const retries = 1")
    }

    @Test("lines pair with their most similar counterpart, as on the site")
    func pairing() {
        let old = "  const retries = 1\n  return fetchJSON(url)"
        let new = "  const retries = 3\n  const backoffMs = 250\n  return withRetry(() => fetchJSON(url), { retries, backoffMs })"
        let lines = WordDiff.lines(old: old, new: new)
        #expect(lines.map(\.kind) == [.removed, .removed, .added, .added, .added])
        #expect(marks(lines[0]) == ["1"])
        #expect(marks(lines[1]).isEmpty) // all of it survives in the new line
        #expect(marks(lines[2]) == ["3"])
        #expect(marks(lines[3]).isEmpty) // a new line: no counterpart, no marks
        #expect(marks(lines[4]) == ["withRetry(() =>", ", { retries, backoffMs })"])
    }

    @Test("spaces around a change stay unmarked, and nothing is lost")
    func spaces() {
        let lines = WordDiff.lines(old: "let a = 1 + 2", new: "let a = 10 + 2")
        #expect(marks(lines[1]) == ["10"])
        #expect(lines[1].text == "let a = 10 + 2")
        #expect(lines.allSatisfy { !$0.segments.contains { $0.changed && $0.text.first?.isWhitespace == true } })
    }

    @Test("a final newline adds no empty line; big edits keep lines without marks")
    func limits() {
        #expect(WordDiff.lines(old: "a\n", new: "b\n").count == 2)
        #expect(WordDiff.lines(old: "", new: "x").map(\.kind) == [.added])
        let many = (0..<60).map { "line \($0)" }.joined(separator: "\n")
        let lines = WordDiff.lines(old: many, new: many + "!")
        #expect(lines.count == 120)
        #expect(lines.allSatisfy { $0.segments.allSatisfy { !$0.changed } })
    }
}

@Suite("When the panel shows")
struct PanelVisibilityTests {
    @Test("it waits while the app that asked is in front, and only then")
    func waits() {
        let iTerm = "com.googlecode.iterm2", claude = "com.anthropic.claudefordesktop"
        #expect(PanelVisibility.waits(askingApp: iTerm, frontmostApp: iTerm, showEverywhere: false))
        #expect(PanelVisibility.waits(askingApp: claude, frontmostApp: "com.Anthropic.ClaudeForDesktop", showEverywhere: false))
        #expect(!PanelVisibility.waits(askingApp: iTerm, frontmostApp: "com.apple.Safari", showEverywhere: false))
        // An app Yaap can't name never holds the panel back.
        #expect(!PanelVisibility.waits(askingApp: nil, frontmostApp: iTerm, showEverywhere: false))
        #expect(!PanelVisibility.waits(askingApp: "", frontmostApp: "", showEverywhere: false))
        #expect(!PanelVisibility.waits(askingApp: iTerm, frontmostApp: nil, showEverywhere: false))
        // The setting turns it off.
        #expect(!PanelVisibility.waits(askingApp: iTerm, frontmostApp: iTerm, showEverywhere: true))
    }

    @Test("the Desktop app's sessions name the Desktop app, whatever the terminal clues say")
    func desktopSessions() {
        let host: JSON = ["entrypoint": "claude-desktop", "termProgram": "iTerm.app"]
        #expect(PanelVisibility.waits(askingApp: SessionHost.bundleID(for: host), frontmostApp: "com.anthropic.claudefordesktop", showEverywhere: false))
    }
}

@Suite("Where the panel sits")
struct PanelPlacementTests {
    // A 1440 x 875 visible frame above a 25 pt Dock, as AppKit gives it (y up).
    let visible = CGRect(x: 0, y: 25, width: 1440, height: 875)
    let size = CGSize(width: 420, height: 300)

    @Test("each corner, 16 pt from the edges")
    func corners() {
        #expect(PanelPlacement.frame(size: size, corner: .topRight, in: visible) == CGRect(x: 1004, y: 584, width: 420, height: 300))
        #expect(PanelPlacement.frame(size: size, corner: .topLeft, in: visible) == CGRect(x: 16, y: 584, width: 420, height: 300))
        #expect(PanelPlacement.frame(size: size, corner: .bottomLeft, in: visible) == CGRect(x: 16, y: 41, width: 420, height: 300))
        #expect(PanelPlacement.frame(size: size, corner: .bottomRight, in: visible) == CGRect(x: 1004, y: 41, width: 420, height: 300))
        // Never taller than the screen allows.
        #expect(PanelPlacement.frame(size: CGSize(width: 420, height: 2000), corner: .topRight, in: visible).height == 843)
    }

    @Test("letting go snaps to the corner nearest the panel's centre")
    func nearest() {
        func at(_ x: CGFloat, _ y: CGFloat) -> PanelCorner {
            PanelPlacement.nearestCorner(to: CGRect(x: x, y: y, width: 420, height: 300), in: visible)
        }
        #expect(at(900, 500) == .topRight)
        #expect(at(100, 600) == .topLeft)
        #expect(at(200, 60) == .bottomLeft)
        #expect(at(1000, 100) == .bottomRight)
        // On a second screen to the left, by its own frame.
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        #expect(PanelPlacement.nearestCorner(to: CGRect(x: -1800, y: 900, width: 420, height: 100), in: left) == .topLeft)
    }

    @Test("it grows away from its corner")
    func grows() {
        let top = PanelPlacement.frame(size: size, corner: .topRight, in: visible)
        let taller = PanelPlacement.resized(top, toHeight: 400, corner: .topRight, within: visible)
        #expect(taller.maxY == top.maxY)
        #expect(taller.height == 400)
        let bottom = PanelPlacement.frame(size: size, corner: .bottomLeft, in: visible)
        let grown = PanelPlacement.resized(bottom, toHeight: 400, corner: .bottomLeft, within: visible)
        #expect(grown.minY == bottom.minY)
        #expect(grown.height == 400)
        #expect(PanelPlacement.resized(top, toHeight: 5000, corner: .topRight, within: visible).height == 843)
    }
}

@Suite("Git branch")
struct GitBranchTests {
    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("yaap-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    @Test("a branch, from the project folder or below it")
    func branch() throws {
        let repo = try folder()
        defer { try? FileManager.default.removeItem(at: repo) }
        try write("ref: refs/heads/feature/retries\n", to: repo.appendingPathComponent(".git/HEAD"))
        #expect(GitBranch.current(in: repo.path) == "feature/retries")
        let sub = repo.appendingPathComponent("src/api")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        #expect(GitBranch.current(in: sub.path) == "feature/retries")
    }

    @Test("a detached HEAD shows a short commit")
    func detached() throws {
        let repo = try folder()
        defer { try? FileManager.default.removeItem(at: repo) }
        try write("2986df8f1c2a4b5e6d7f8a9b0c1d2e3f4a5b6c7d\n", to: repo.appendingPathComponent(".git/HEAD"))
        #expect(GitBranch.current(in: repo.path) == "2986df8")
    }

    @Test("a worktree's .git file names the real git folder")
    func worktree() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("ref: refs/heads/sprint-1\n", to: root.appendingPathComponent("main/.git/worktrees/wt/HEAD"))
        let worktree = root.appendingPathComponent("wt")
        try write("gitdir: ../main/.git/worktrees/wt\n", to: worktree.appendingPathComponent(".git"))
        #expect(GitBranch.current(in: worktree.path) == "sprint-1")
    }

    @Test("outside a repository, or with garbage in HEAD: nothing")
    func nothing() throws {
        let plain = try folder()
        defer { try? FileManager.default.removeItem(at: plain) }
        // A temporary folder isn't in a repository (unless the system's is).
        let branch = GitBranch.current(in: plain.path)
        #expect(branch == nil || GitBranch.current(in: "/") == branch)
        try write("not a ref\n", to: plain.appendingPathComponent(".git/HEAD"))
        #expect(GitBranch.current(in: plain.path) == nil)
    }
}
