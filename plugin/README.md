# yaap (Claude Code plugin)

This plugin connects Claude Code to the **Yaap** app. Claude Code's permission requests and questions then show up in Yaap's floating panel, so you can answer them without switching back to Claude. It works in the terminal and in the Claude desktop app's Code tab.

**It needs the Yaap app.** Without it, the plugin does nothing and Claude Code behaves exactly as before.

## Install

```
/plugin install yaap --marketplace cesarvenzac/yaap
```

Or from a shell:

```bash
claude plugin install yaap@yaap --scope user
```

Install it at **user** scope, so it works in every project and in the Desktop app.

## What it does

The hooks in [hooks/hooks.json](hooks/hooks.json) all run [scripts/yaap-hook](scripts/yaap-hook). That script starts `yaap-bridge` from the Yaap app; see [../bridge/](../bridge/).

| Hook | What Yaap does with it |
|---|---|
| `PermissionRequest` | Shows the request as a card and sends back Allow, Deny, or "always allow" (one of Claude's own suggestions). For a question (`AskUserQuestion`), shows Claude's questions and sends back your answers. Timeout: 1 hour. |
| `PostToolUse`, `PostToolUseFailure`, `UserPromptSubmit`, `Stop`, `StopFailure`, `Notification`, `SessionStart`, `SessionEnd` | Removes cards you already answered in Claude, and keeps the session list up to date. These calls never wait. |

**Claude never waits for Yaap.** Claude's own prompt or question screen still appears, and whichever you answer first wins (tested in the terminal and the Desktop app). Version 0.1.0 also hooked `PreToolUse` for questions; Claude waits for that hook, so it's gone, and the bridge ignores it if an older install still runs it.

`yaap-hook` looks for the bridge in `$YAAP_BRIDGE`, then `~/Library/Application Support/Yaap/bin/yaap-bridge` (the app links it there), then `/Applications/Yaap.app/Contents/Helpers/yaap-bridge`. If it finds none, it exits quietly.

## Privacy

Everything stays on your computer: the plugin only talks to the Yaap app through a socket that only your user account can open.
- For **permission requests and questions**, the app receives the request.
- For **other events**, it receives only the session ID, folder, event name, tool name and input. It never sees tool output, your prompts or Claude's replies.
