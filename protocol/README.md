# Yaap protocol v1

These are the messages between **yaap-bridge**, which Claude Code's hooks run, and the **Yaap app**. The reference implementation is in Rust: [`bridge/src/protocol.rs`](../bridge/src/protocol.rs) for messages and hook output, and [`bridge/src/cards.rs`](../bridge/src/cards.rs) for when a card goes away. [`yaap-dev-app`](../bridge/src/bin/yaap-dev-app.rs) is a working app built on them. The macOS and Windows apps must behave the same.

## Transport

- **macOS:** a Unix domain socket at `~/Library/Application Support/Yaap/yaap.sock`. The app creates its folder with mode `0700` and the socket with `0600`. It also checks each peer's user ID (`getpeereid`) and drops anyone else.
- **Windows (Phase 4):** a named pipe `\\.\pipe\yaap-<user SID>`, with an ACL limited to the current user.
- **Linux:** for development only. The socket is at `$XDG_RUNTIME_DIR/yaap/yaap.sock`.
- `YAAP_SOCKET` overrides the path, for tests and development.
- **Framing:** one UTF-8 JSON object per line, and one connection per message (requests stay open until decided).

## Who sends what

| Hook (from the plugin) | Bridge command | Message | Waits for a reply? |
|---|---|---|---|
| `PermissionRequest` | `yaap-bridge permission` | `request`, kind `permission`; kind `question` when the tool is `AskUserQuestion` (see rule 6) | yes, up to the hook's 1 h timeout |
| `PostToolUse`, `PostToolUseFailure`, `UserPromptSubmit`, `Stop`, `StopFailure`, `Notification`, `SessionStart`, `SessionEnd` | `yaap-bridge event` | `event` | no: sends and exits |

If the bridge can't connect because the app isn't running, it exits 0 at once with no output, and Claude Code shows its own prompt.

Plugin 0.1.0 also ran `yaap-bridge question` on `PreToolUse` for `AskUserQuestion`. The bridge now returns at once with no output for it, without connecting (rule 6).

## Messages

### Bridge → app: `request`

```json
{
  "type": "request",
  "v": 1,
  "id": "1a2b-18c9f…",
  "kind": "permission",
  "sentAt": 1764345600123,
  "hook": { "…": "the hook payload, unchanged" },
  "host": { "app": "iTerm", "bundleId": "com.googlecode.iterm2", "termProgram": "iTerm.app",
            "entrypoint": "cli", "itermSession": "w0t0p0:6FC2…", "claudePid": 4242 },
  "sessionTitle": "Fix the panel's queue",
  "bridge": "0.1.0"
}
```

- **`kind`:** `permission` or `question`. A question is a `PermissionRequest` for `AskUserQuestion`, which Claude sends while its own question screen shows, in the terminal (Sprint 1) and in the Desktop app (Nov 29).
- **`hook`:** the full payload, because the card shows `tool_input`. See [fixtures/](fixtures/) for real examples. Permission requests have no `tool_use_id`, questions included.
- **`host`:** read from a fixed list of environment variables, all optional. `app` is a friendly name. `bundleId` comes from `__CFBundleIdentifier`, `termProgram` from `TERM_PROGRAM`. `entrypoint` comes from `CLAUDE_CODE_ENTRYPOINT`: `cli`, or `claude-desktop` in the Desktop app. Then `itermSession`, `termSession`, `tmuxPane`, `hostSessionId` (the Desktop app's session) and `claudePid`. No other environment variable is ever read.
- **`sentAt`:** milliseconds since the epoch, taken when the hook ran.
- **`sessionTitle`** (optional): the session's title, for the card's strip. The bridge reads it from the end of the session's transcript (`hook.transcript_path`): the last 256 KiB, and only its `custom-title` lines (the name you gave the session) and `ai-title` lines (the one Claude wrote), the latest winning, a name you gave over Claude's. One line, at most 120 characters. Absent when the session has none yet. Nothing else of the transcript is read ([`session.rs`](../bridge/src/session.rs)).

### Bridge → app: `event`

```json
{ "type": "event", "v": 1, "sentAt": 1764345601456,
  "hook": { "session_id": "…", "hook_event_name": "PostToolUse", "tool_name": "Bash", "tool_input": { "…": "…" } },
  "host": { "…": "as above" }, "bridge": "0.1.0" }
```

`hook` keeps only `session_id`, `cwd`, `hook_event_name`, `permission_mode`, `tool_name`, `tool_input`, `tool_use_id`, `notification_type`, `source` and `reason`. Tool output, prompts, Claude's replies and transcript paths never reach the app: they are private, and tool output can be megabytes.

### App → bridge: `decision`

```json
{ "type": "decision", "id": "1a2b-18c9f…", "action": "allow" }
{ "type": "decision", "id": "…", "action": "allow", "updatedPermissions": [ { "…": "an addRules entry from hook.permission_suggestions" } ] }
{ "type": "decision", "id": "…", "action": "deny", "message": "Not now" }
{ "type": "decision", "id": "…", "action": "answer", "answers": { "Favourite colour?": "Green", "Which fruits?": "Apple, Cherry" } }
{ "type": "decision", "id": "…", "action": "pass" }
```

## What the bridge prints

| Request | Decision | Printed for Claude Code |
|---|---|---|
| permission | `allow` | `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}`, plus `updatedPermissions` when kept (see rules) |
| permission | `deny` | `… "decision":{"behavior":"deny","message":"<message, or 'Denied in Yaap.'>"}` |
| question | `answer` (every question answered) | `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow","updatedInput":{<the original tool_input>, "answers":{…}}}}}` |
| any | `pass`, a mismatch (e.g. `answer` for a permission), wrong `id`, garbage, closed socket | nothing: Claude Code shows its own prompt |

## Rules

1. **Fail open to Claude's own prompt.** The bridge always exits 0. It prints valid hook JSON or nothing, and never writes to stderr. Logging is off unless `YAAP_BRIDGE_LOG` names a file.
2. **Only a user action approves.** The app never sends `allow` or `answer` on its own.
3. **"Always allow" comes from Claude.** The bridge keeps an `updatedPermissions` entry only if it is an `addRules` entry found in `hook.permission_suggestions`. Others are dropped and the decision stays a plain allow. `setMode` is never offered, because the Desktop app ignores it from hooks (Phase 0). The wording comes from `describe_always_allow`, e.g. *"Always allow \`touch a.txt\` in this project (just you)"*.
4. **Answers keep the questions.** `updatedInput` replaces the whole input, so the bridge copies the original `tool_input` and adds `answers`, keyed by question text. A multi-select answer is the labels joined by `", "`. Free text is allowed (Claude's "Other"). If any question is missing an answer, the bridge prints nothing.
5. **The bridge, not the app, writes hook output.** There's one place to follow changes in Claude Code's hook format.
6. **Never hold Claude back.** Claude waits for a `PreToolUse` hook on `AskUserQuestion` before it takes an answer from its own question screen: the terminal shows only "running PreToolUse hook" (Sprint 1, Nov 28, CLI 2.1.332), and the Desktop app shows its screen but its Approve button keeps loading (Nov 29; in Phase 0 it took the first answer). So Yaap never takes a question from `PreToolUse`. Right after that hook, Claude sends a `PermissionRequest` for `AskUserQuestion` *while* its question screen shows, in the terminal and in the Desktop app. The bridge sends that as a question card (`card_kind`), and the first answer wins: yours in Yaap goes back as the request's `updatedInput`, and one in Claude runs the tool, which withdraws the card.
7. **The Desktop app's own tools stay in Claude.** The app answers a request for an `mcp__ccd_*` tool (such as `mcp__ccd_session__start_session`) with `pass` at once, and leaves those tools out of its session list: the Desktop app has its own UI for them (`is_host_internal_tool`).

## When a card goes away

Claude Code **does not cancel the hook** when you answer in Claude's own prompt or question screen (Phase 0): the bridge just keeps waiting. So the app withdraws cards itself. It removes the card and replies `pass`, and the waiting bridge exits quietly.

A card is withdrawn when an `event` arrives with the same `session_id`, a `sentAt` at or after the card's, and one of these:

| Event | Withdraws | Why |
|---|---|---|
| `PostToolUse` / `PostToolUseFailure` for **the same call** | yes | It ran, so it was allowed in Claude. Same call means the same `tool_use_id` when both have one, otherwise the same `tool_name` and `tool_input`. For `AskUserQuestion`, only `tool_input.questions` is compared, because the tool runs with `answers` added. |
| `Stop`, `StopFailure`, `SessionEnd`, `UserPromptSubmit` | yes | The turn ended or the session moved on, so it was answered or abandoned. `Stop` doesn't fire after an interrupt, and No in Claude's terminal prompt is one (Esc); Claude ends the hook then, so the bridge disconnects (below). |
| `Notification` with `notification_type: idle_prompt` | yes | Claude has been idle for a minute. |
| `Notification` `permission_prompt`, `PostToolUse` of another call, `PreToolUse` | **no** | With parallel tool calls, other calls can run while this one still waits. |

The app also withdraws a card when its bridge disconnects (the hook timed out or was killed, as when you say No in Claude's terminal prompt: Claude Code 2.1.336), and it may withdraw a session's cards when `host.claudePid` is no longer running.

## Shared test vectors

[vectors/](vectors/) holds cases every implementation must pass: [`settles.json`](vectors/settles.json) for when a card goes away, and [`always-allow.json`](vectors/always-allow.json) for which options are offered and how they're worded. The Rust reference runs them in `bridge/tests/vectors.rs`, and the macOS and Windows apps run the same files.

## Fixtures

[fixtures/](fixtures/) holds real hook payloads recorded from Claude Code 2.1.332 (headless CLI; plan approval, `ExitPlanMode`, in an interactive session), with paths and IDs scrubbed: a Bash command, an edit, a new file, a notebook cell, reading outside the project, a web search, a plan, and a question. The bridge tests use them. Payloads recorded in the Desktop app go here too, scrubbed first.
