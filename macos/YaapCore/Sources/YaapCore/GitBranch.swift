import Foundation

/// The git branch a session's project is on, for the card's "who is asking"
/// line. Read from the repository's `HEAD` file, never by running git: the
/// panel must stay quick, and reading needs nothing installed.
public enum GitBranch {
    /// The branch checked out in the repository holding `folder`, or a short
    /// commit when HEAD is detached; nil outside a repository or when it
    /// can't be read. Works in worktrees, whose `.git` is a file naming the
    /// real git folder.
    public static func current(in folder: String) -> String? {
        var dir = URL(fileURLWithPath: folder).standardizedFileURL
        for _ in 0..<40 {
            let dotGit = dir.appendingPathComponent(".git")
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: dotGit.path, isDirectory: &isDir) {
                let gitDir = isDir.boolValue ? dotGit : linkedGitDir(dotGit, from: dir)
                return gitDir.flatMap { head(in: $0) }
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { return nil }
            dir = parent
        }
        return nil
    }

    /// A `.git` file: "gitdir: <path>", the path absolute or relative to the
    /// worktree.
    static func linkedGitDir(_ file: URL, from dir: URL) -> URL? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        let prefix = "gitdir:"
        guard let line = text.split(separator: "\n").first(where: { $0.hasPrefix(prefix) }) else { return nil }
        let path = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        guard !path.isEmpty else { return nil }
        return path.hasPrefix("/") ? URL(fileURLWithPath: path) : dir.appendingPathComponent(path).standardizedFileURL
    }

    /// "ref: refs/heads/main" → "main"; a commit → its first 7 characters.
    static func head(in gitDir: URL) -> String? {
        guard let text = try? String(contentsOf: gitDir.appendingPathComponent("HEAD"), encoding: .utf8) else { return nil }
        let head = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if head.hasPrefix("ref:") {
            let ref = head.dropFirst(4).trimmingCharacters(in: .whitespaces)
            let branch = ref.hasPrefix("refs/heads/") ? String(ref.dropFirst("refs/heads/".count)) : ref
            return branch.isEmpty ? nil : branch
        }
        let isCommit = head.count >= 7 && head.allSatisfy(\.isHexDigit)
        return isCommit ? String(head.prefix(7)) : nil
    }
}
