# Security

Yaap sees what Claude Code wants to do on your Mac, and it can say yes. So it does as little as it can, keeps everything on your Mac, and never says yes without you.

This page describes how Yaap protects you and how to report a problem. The details are in [protocol/README.md](protocol/README.md).

## Reporting a vulnerability

Please don't open a public issue for a security problem. Report it privately on GitHub instead: **[report a vulnerability](https://github.com/cesarvenzac/yaap/security/advisories/new)** (the repository's Security tab → Report a vulnerability). Only the maintainer sees it.

Tell us what you did, what happened, and the versions of Yaap, macOS and Claude Code. Only the latest release gets security fixes.

## How Yaap stays safe

### Local only

- Yaap opens no network port. Nothing listens on the network.
- It sends nothing about you off your Mac: no telemetry, no analytics, no account.
- The one request it makes is for its update feed on GitHub (Sparkle), and only after you've said yes to update checks. An update installs only if it's signed with the maintainer's key, which the app checks against the public key it carries.
- The hook and the app talk over a Unix domain socket on your Mac.

### Only you can reach it

- The socket is at `~/Library/Application Support/Yaap/yaap.sock`.
- The app creates its folder with mode `0700` and the socket with mode `0600`, so only your user account can open them.
- On every connection the app checks the other side's user ID with `getpeereid`. Anyone who isn't you is dropped.

### Nothing happens without a click

- There is no auto-approve mode. The app never sends an allow or an answer on its own.
- Buttons only work 0.4 s after a card appears or moves to the front, so a click meant for something else can't land on Allow. The app checks this twice: the buttons are disabled, and the app refuses an answer that comes too early or isn't for the card at the front.
- Return and Escape work only after you click into the panel. Showing a card never takes focus from the app you're typing in. There is no global shortcut.

### "Always allow" only offers Claude's own suggestions

- Yaap offers only the `addRules` suggestions that Claude Code sends with the request (`permission_suggestions`). It never makes up a rule.
- The wording is exact: for a shell command, that exact command, in this project.
- The bridge checks again before answering. A rule that isn't one of Claude's suggestions is dropped, and the answer stays a plain allow.
- Mode switches (`setMode`) are never offered.
- Claude Code saves these rules in its own settings, as if you had picked them in its prompt. Remove them there.

### If Yaap is down, Claude asks as usual

The hook fails open: when in doubt, it gets out of the way.

- If the app isn't installed, the plugin's hook reads its input and exits with no output.
- If the app isn't running or can't be reached, the bridge exits within milliseconds with no output.
- A broken message, a wrong ID or a closed connection mean the same: no output.
- In every case Claude Code shows its own prompt. It shows it anyway, alongside the card, and the first answer wins.

### What the app sees

- For a permission request or a question, the app gets Claude Code's hook payload: it needs the command or the edit to show it to you.
- For other session events, the bridge strips the payload first. Tool output, prompts, Claude's replies and transcript paths never reach the app.
- The app's log records which app a card came from, how it ended and how long it waited. Never the command, the edit or the answer.
- The bridge logs nothing unless the `YAAP_BRIDGE_LOG` environment variable names a file.

### Signed builds

- Every release is signed with a Developer ID, notarized by Apple, and stapled. The bridge ships inside the signed app.
- Releases are built from this repository. To build Yaap yourself, see [macos/README.md](macos/README.md).
- To check your copy:

  ```bash
  spctl --assess --verbose /Applications/Yaap.app
  ```

  It should say `accepted` and `source=Notarized Developer ID`.

## What Yaap can't protect you from

- **Programs running as you.** Anything running under your user account can already do what you can, including talking to Yaap's socket or changing Claude Code's settings. Yaap's boundary is your user account.
- **Approving the wrong thing.** Yaap shows the full command, the edit or the tool's input. Read it before you click Allow.
