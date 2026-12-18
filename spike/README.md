# Phase 0 spike

This test kit answers the questions Yaap's design depends on, by watching what Claude Code really does on a Mac. It is not the Yaap app. It is a Claude Code plugin (`yaap-spike`) made of three parts:

- **A recorder.** A hook that logs every hook call to `~/yaap-spike/events.jsonl`.
- **A hold mode.** It waits without deciding, so you can see what Claude does meanwhile.
- **A popup mode.** A plain macOS dialog that answers permission requests and questions.

> **Privacy:** the log holds commands, file contents and paths from your sessions. Keep it local. Share the filled-in results table, not the raw log.

## Setup (about 5 minutes)

1. Clone the repo:
   ```bash
   git clone https://github.com/cesarvenzac/yaap ~/yaap
   ```
2. In Claude Code in a terminal, add this repo as a marketplace and install the test plugin. Choose **user** scope when asked, so it applies in every app.
   ```
   /plugin marketplace add cesarvenzac/yaap
   /plugin install yaap-spike@yaap
   ```
   Restart any Claude Code sessions that are already open.
3. Make a throwaway folder to test in:
   ```bash
   mkdir -p ~/yaap-playground
   ```
4. Check it works: start Claude Code in `~/yaap-playground`, then run:
   ```bash
   python3 ~/yaap/spike/tools/report.py
   ```
   You should see a `SessionStart` row.

Use the default permission mode (Manual / "ask") in every test.

**Switching modes:** the hook reads the first line of `~/yaap-spike/mode`. No restart is needed.

```bash
echo log > ~/yaap-spike/mode        # record only (default)
echo "hold 30" > ~/yaap-spike/mode  # wait 30 s without deciding
echo popup > ~/yaap-spike/mode      # answer with a dialog
```

**Trigger prompt** (writing a file needs approval, while `echo` often doesn't):

> Run exactly this one shell command with the Bash tool: `touch made-by-yaap-1.txt`

Change the number each time so Claude doesn't skip a file that already exists.

**Hosts to test:**
- **Terminal**: Terminal, iTerm or Ghostty.
- **VS Code**: the Claude Code extension.
- **Desktop**: the Claude desktop app, Code tab, a local session on `~/yaap-playground`.

## Experiments

### E1. Do the hooks fire? (mode `log`)
In each host: start a session, send the trigger prompt, and approve it in Claude.
Run `report.py`. You should see `PermissionRequest  Bash` with the host's name in the **app** column.
If a host shows nothing, its sessions don't load user plugins. Try the settings snippet at the bottom of this page and note which method worked.

### E2. What does Claude do while the hook waits? (mode `hold 30`)
1. Send the trigger prompt. Note when Claude's own prompt appears: at once, after 30 s, or never.
2. Send it again and answer in Claude after about 5 s. Then run `report.py --last 3` and look at the outcome:
   - `killed:TERM` (or `INT`/`HUP`) means Claude cancelled the hook.
   - `held 30s, no decision` means the hook kept running.
   - `no end record` means the hook was killed hard.

### E3. Can the dialog decide? (mode `popup`)
1. Trigger, then click **Allow**. The command should run without Claude's own prompt.
2. Trigger, then click **Deny**. Claude should say it was denied.
3. Trigger, then click **More… → Answer in Claude instead**. Claude's own prompt should appear.
4. In VS Code and Desktop: trigger, leave the dialog open, and answer in Claude instead. Does the dialog close by itself? The report shows `killed:… while dialog open`.

The test dialog takes focus. The real panel won't.

### E4. Questions (mode `popup`)
Prompt:
> Use the AskUserQuestion tool to ask me two questions: my favourite colour (Red, Green, Blue), and which fruits I like (Apple, Banana, Cherry, more than one allowed). Then repeat my answers word for word.

Pick in the dialogs, then check:
- Did Claude repeat your answers correctly?
- Did Claude's own question UI appear as well?
- In `report.py`, is there a `PermissionRequest  AskUserQuestion` row too?

### E5. Always allow (mode `popup`)
1. Trigger, then choose **More…** and pick a suggestion.
2. Trigger a similar command again. Does it run with no dialog and no prompt?

`report.py --suggestions` shows what Claude Code offered each time.

### E6. Notifications and session states (mode `log`)
1. Trigger and leave Claude's prompt unanswered for 15 s, then answer.
2. Let Claude finish and wait 70 s without typing.
3. Close the session.

The report should show `Notification permission_prompt` (about 6 s in), `Stop`, `Notification idle_prompt` (about 60 s after finishing) and `SessionEnd`. Note the times for each host.

### E7. Two sessions at once (mode `popup`)
Open two sessions and trigger both. Do two dialogs appear? Yaap needs a queue if they do.

### E8. Timeout (optional, mode `hold 620`)
Trigger, wait 10 minutes, and note what Claude does at 600 s.

## Results

**Phase 0 finished on Nov 28, 2026** (macOS, iTerm 3.7.9, Claude desktop app with Claude Code 2.1.331, CLI 2.1.332). VS Code was skipped; the Desktop Code tab is the main target. Not tested: VS Code, the popup and questions in the terminal, two requests at once, and the 600 s timeout.

| Question | Terminal | VS Code | Desktop Code tab |
|---|---|---|---|
| E1 plugin hooks fire? | ✅ iTerm (user-scope plugin) | skipped | ✅ the same user-scope plugin, installed from the terminal, loads here |
| E1 "app" column shows | `iTerm` (env: `TERM_PROGRAM=iTerm.app`, `ITERM_SESSION_ID` = the tab) | skipped | `Claude`: the chain is Desktop's own Claude Code (a nested `claude.app` in `~/Library/Application Support/Claude/claude-code/<version>/`) → `/Applications/Claude.app` |
| E2 Claude's own prompt while hook waits (at once / after / never) | **at once** (Claude finished 7 s in, hook still waiting) | skipped | **at once** (Claude finished 9 s in, hook still waiting) |
| E2 answering in Claude → hook outcome | **not cancelled**: ran the full 30 s (`held 30s`) | skipped | **not cancelled**: both runs went the full 30 s |
| E3 Allow / Deny from dialog work? | not tested | skipped | ✅ both. Claude's own prompt closes by itself |
| E3 dialog closes when answered in Claude? | (Round 2: hook not cancelled) | skipped | ❌ stays open. A late Deny (36 s) changed nothing in Claude |
| E4 answers reach Claude? | not tested | skipped | ✅ single and multi-select, repeated word for word |
| E4 Claude's own question UI also shown? | not tested | skipped | yes, and it closes when answered in the popup. Answering there leaves the popup open |
| E4 PermissionRequest fires for AskUserQuestion? | not tested | skipped | **no**: only `PreToolUse` |
| E5 always-allow sticks? | not tested | skipped | `addRules` ✅ saved to `.claude/settings.local.json` (exact command only). `setMode acceptEdits` ❌ ignored: still Manual, kept asking |
| E6 permission_prompt / idle_prompt timing | 6 s after the request / 60 s after `Stop` | skipped | 6 s after the request / not checked |
| E7 two requests at once? | not tested | skipped | not tested |
| E8 at 600 s | not tested | skipped | not tested |

Optional: run `python3 ~/yaap/spike/tools/report.py --fixtures ~/yaap-spike/fixtures` to save one payload per kind of call. Scrub the paths, commands and file contents before sharing them.

### What Round 3 means for the design

- **The core idea works in the Desktop app.** Allow, Deny and answers to Claude's questions all work from a window outside Claude, and Claude's own prompt or question screen closes by itself.
- **Questions arrive only as `PreToolUse` on `AskUserQuestion`**, never as `PermissionRequest`.
- **"Always allow" rules (`addRules`) work** and are saved where Claude says (`localSettings` = the project's `.claude/settings.local.json`). For a shell command Claude suggests the exact command only, so Yaap must say that in plain words ("Always allow `touch test-14.txt` in this project").
- **Mode switches (`setMode`) sent by a hook are ignored by the Desktop app.** Yaap won't offer them.
- **Late answers are harmless.** A Deny clicked 36 s after you'd already approved in Claude changed nothing.

### What Round 2 means for the design

- **First answer wins in both apps, and Claude never waits for Yaap.** The terminal doesn't freeze, so Yaap needs no terminal-specific routing.
- **Claude doesn't tell the hook when you answer in Claude.** The hook keeps running until it decides or times out (600 s by default). Yaap must spot that the session has moved on and withdraw the card itself. Signals for that: a later hook event from the same `session_id` (`PostToolUse`, `Stop`, the next `PreToolUse`), or `CLAUDE_PID` exiting. The bridge must then exit with no output.
- When you answer within about 6 s, no `Notification permission_prompt` fires.

### Other findings (Round 1, Nov 28)

- In **auto mode** Claude approved the command itself: `PreToolUse` fired but no `PermissionRequest`, so Yaap has nothing to show. That is the behaviour we want.
- The Desktop app runs an internal tool, `mcp__ccd_turn__wrap_up`, at the end of a turn. It shows up in `PreToolUse`. Yaap must ignore it in the session list.
- `SessionEnd` gives `reason: prompt_input_exit` when you type `/exit`.
- The Desktop app ships its own Claude Code (2.1.331 here, while the CLI was 2.1.332), so the two can differ in version.
- Hooks see `CLAUDE_CODE_ENTRYPOINT` (`cli` in the terminal), `CLAUDE_PID` and `CLAUDE_CODE_SESSION_ID` in their environment. `CLAUDE_PID` lets Yaap notice a session has ended.
- The parent chain can stop early (one iTerm window stopped at `-zsh`). `TERM_PROGRAM` and `__CFBundleIdentifier` still name the app, so Yaap should use both clues.

## Already checked on Linux

These ran in a headless Claude Code CLI (2.1.332) with a stand-in for the dialog:
- Plugin hooks fire.
- `PermissionRequest` reaches the hook.
- An `allow` printed by the hook runs the command with no prompt.

The real payloads are in [../protocol/fixtures/](../protocol/fixtures/). `AskUserQuestion` isn't available headless, so E4 needs a Mac.

## Tests

```bash
node spike/test/popup.test.js   # the dialog logic, with fake dialogs
bash spike/test/hook.test.sh    # the hook script and report.py
```

## Remove it afterwards

```
/plugin uninstall yaap-spike@yaap
```
```bash
rm -rf ~/yaap-spike ~/yaap-playground
```

## If a host doesn't load the plugin: settings snippet

Merge this into `~/.claude/settings.json`, then restart that host's sessions:

```bash
sed "s#__YAAP__#$HOME/yaap#g" ~/yaap/spike/settings-snippet.json
```

Remove it again when you're done.
