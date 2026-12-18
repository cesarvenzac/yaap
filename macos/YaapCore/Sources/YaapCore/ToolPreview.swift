import Foundation

/// What a permission card shows about the tool call (macos/README.md).
public enum ToolPreview: Sendable, Equatable {
    /// `Bash`: the full command, never cut short, and Claude's description.
    case command(String, description: String?)
    /// `Edit`: the file and old → new.
    case edit(file: String, old: String, new: String, replaceAll: Bool)
    /// `Write`: the file, and what goes in it.
    case write(file: String, content: String)
    /// `WebFetch`: the URL.
    case fetch(url: String)
    /// `NotebookEdit`: the notebook, the cell, its new source, and whether
    /// the cell is replaced, inserted or deleted (`edit_mode`).
    case notebook(file: String, cell: String?, source: String, mode: NotebookMode)
    /// `Read`, outside the project: the file.
    case read(file: String)
    /// `WebSearch`: the query.
    case search(query: String)
    /// `ExitPlanMode`: Claude's plan, in Markdown.
    case plan(String)
    /// Anything else: the tool, its MCP server if any, and its input as JSON.
    case tool(name: String, mcpServer: String?, input: String)

    public enum NotebookMode: String, Sendable { case replace, insert, delete }

    public init(hook: JSON) {
        let tool = hook["tool_name"].string ?? "?"
        let input = hook["tool_input"]
        switch tool {
        case "Bash" where input["command"].string != nil:
            self = .command(input["command"].string!, description: input["description"].string)
        case "Edit" where input["file_path"].string != nil && input["old_string"].string != nil && input["new_string"].string != nil:
            self = .edit(
                file: input["file_path"].string!,
                old: input["old_string"].string!,
                new: input["new_string"].string!,
                replaceAll: input["replace_all"].bool ?? false
            )
        case "Write" where input["file_path"].string != nil:
            self = .write(file: input["file_path"].string!, content: input["content"].string ?? "")
        case "WebFetch" where input["url"].string != nil:
            self = .fetch(url: input["url"].string!)
        case "NotebookEdit" where input["notebook_path"].string != nil:
            self = .notebook(
                file: input["notebook_path"].string!,
                cell: input["cell_id"].string,
                source: input["new_source"].string ?? "",
                mode: input["edit_mode"].string.flatMap(NotebookMode.init(rawValue:)) ?? .replace
            )
        case "Read" where input["file_path"].string != nil:
            self = .read(file: input["file_path"].string!)
        case "WebSearch" where input["query"].string != nil:
            self = .search(query: input["query"].string!)
        case "ExitPlanMode" where input["plan"].string != nil:
            self = .plan(input["plan"].string!)
        default:
            self = .tool(name: tool, mcpServer: ToolPreview.mcpServer(hook: hook), input: input.prettyPrinted())
        }
    }

    /// The MCP server of an MCP tool: `mcp_server` if the payload has it,
    /// otherwise from the name (`mcp__<server>__<tool>`).
    public static func mcpServer(hook: JSON) -> String? {
        if let server = hook["mcp_server"].string, !server.isEmpty { return server }
        guard let name = hook["tool_name"].string, name.hasPrefix("mcp__") else { return nil }
        let parts = name.dropFirst(5).components(separatedBy: "__")
        guard parts.count >= 2, !parts[0].isEmpty else { return nil }
        return parts[0]
    }

    /// A plan's title: its first heading, without "Plan:", or nil.
    public static func planTitle(_ plan: String) -> String? {
        for line in plan.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("#") else { continue }
            let rest = text.drop(while: { $0 == "#" })
            guard rest.first == " " else { continue } // "#tag" isn't a heading
            var title = rest.trimmingCharacters(in: .whitespaces)
            if title.lowercased().hasPrefix("plan:") { title = title.dropFirst(5).trimmingCharacters(in: .whitespaces) }
            if !title.isEmpty { return title }
        }
        return nil
    }

    /// Lines in a file's text, not counting a final newline.
    public static func lineCount(_ text: String) -> Int {
        if text.isEmpty { return 0 }
        var lines = 1
        for byte in text.utf8 where byte == 0x0A { lines += 1 }
        return text.hasSuffix("\n") ? lines - 1 : lines
    }
}
