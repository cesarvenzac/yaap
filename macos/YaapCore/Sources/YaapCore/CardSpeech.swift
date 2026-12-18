import Foundation

/// What VoiceOver says for a card (design/README.md, Accessibility): who is
/// asking, then what. It's the card's label, and what's announced when a card
/// comes to the front of a panel on screen, since the panel never takes the
/// keys by itself.
///
/// "Permission request from web-app on branch main, in iTerm: Bash command,
/// run the test suite, one file at a time. npm test -- --runInBand."
public enum CardSpeech {
    public static func summary(kind: RequestKind, project: String?, branch: String?, app: String?,
                               preview: ToolPreview, questions: [Question]) -> String {
        var who = kind == .question ? "Question" : "Permission request"
        if let project, !project.isEmpty { who += " from \(project)" }
        if let branch, !branch.isEmpty { who += " on branch \(branch)" }
        if let app, !app.isEmpty { who += ", in \(app)" }
        let what = kind == .question ? asked(questions) : wanted(preview)
        return "\(who): \(what)"
    }

    /// A permission's preview in words.
    static func wanted(_ preview: ToolPreview) -> String {
        switch preview {
        case .command(let command, let description):
            if let description = midSentence(description) { return "Bash command, \(description). \(command)" }
            return "Bash command. \(command)"
        case .edit(let file, let old, let new, _):
            let diff = WordDiff.lines(old: old, new: new)
            let added = diff.filter { $0.kind == .added }.count
            return "Edit \(name(file)), \(lines(added)) added, \(diff.count - added) removed"
        case .write(let file, let content):
            return "Write \(name(file)), \(lines(ToolPreview.lineCount(content)))"
        case .notebook(let file, let cell, _, let mode):
            switch mode {
            case .replace: return "Notebook \(name(file))" + (cell.map { ", \($0)" } ?? "")
            case .insert: return "Notebook \(name(file)), new cell"
            case .delete: return "Notebook \(name(file)), delete " + (cell ?? "a cell")
            }
        case .read(let file):
            return "Read \(file)"
        case .search(let query):
            return "Web search, \(query)"
        case .fetch(let url):
            return "Fetch \(url)"
        case .plan(let plan):
            return "Plan, \(ToolPreview.planTitle(plan) ?? "Claude's plan")"
        case .tool(let tool, let server, _):
            if let server {
                let short = tool.components(separatedBy: "__").dropFirst(2).joined(separator: "__")
                return "\(server) tool, \(short.isEmpty ? tool : short)"
            }
            return "Tool, \(tool)"
        }
    }

    /// The questions in words: the first one, and how many there are.
    static func asked(_ questions: [Question]) -> String {
        guard let first = questions.first else { return "a question" }
        return questions.count == 1 ? first.text : "\(questions.count) questions. First: \(first.text)"
    }

    /// "Run the tests" → "run the tests", to follow a comma; "API docs" stays.
    static func midSentence(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let trimmed = text.hasSuffix(".") ? String(text.dropLast()) : text
        let chars = Array(trimmed)
        if chars.count > 1, chars[0].isUppercase, chars[1].isLowercase {
            return chars[0].lowercased() + String(chars.dropFirst())
        }
        return trimmed
    }

    private static func name(_ path: String) -> String { (path as NSString).lastPathComponent }

    private static func lines(_ count: Int) -> String { count == 1 ? "1 line" : "\(count) lines" }
}
