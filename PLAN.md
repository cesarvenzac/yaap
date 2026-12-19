# Yaap plan

**Yaap ("Your Agent's Approval Panel")** is a small floating panel for approving Claude Code's permission requests and answering its questions, so you never have to switch back to Claude to do it. It ships for macOS first, then Windows. It is free and open source (MIT).

**Status (Dec 9, 2026):** Phase 0 is done ([results](#phase-0-results-nov-28-2026)), and Phase 1 had its week of daily use (M1, Dec 6). The app side of the [1.0 scope](#macos-10-scope) was built ahead of Sprint 2 (Nov 29). **0.9.0 is signed with the Developer ID and notarized (Dec 9)**, with its update feed signed; it is on the maintainer's Mac, not published. Still for M2: a try from the DMG in a clean user account. Next: the public beta on Monday, Dec 14 ([On the day](#on-the-day-dec-14)), then macOS 1.0 on Tuesday, Dec 22.

## Roadmap

Work runs in **one-week sprints**, Monday to Sunday. Each sprint has one goal, landed on `main` before the next starts. The repo goes public, quietly, when the beta starts; the loud launch comes a week later.

### Milestones

| Milestone | Date | Done when |
|---|---|---|
| **M1 Daily driver** (Phase 1) | Sun Dec 6 | A week of daily use without Yaap getting in the way, and the four things to watch recorded. |
| **M2 Beta build** (0.9) | Sun Dec 13 | The 1.0 scope below is built, signed and notarized, and updates through Sparkle. |
| **M3 Public beta** | Fri Dec 18 (planned Dec 14) | Done: the public repository, the site on its domain with Download on, and 0.9.0 on GitHub Releases. Public but not announced, no waitlist, no invitations: testers are to find it on their own (Dec 18). |
| **Go / no-go** | Sun Dec 20 | Announce on Tue Dec 22 if: the maintainer's install from the site's DMG in a clean user account passes (no Gatekeeper warning, the welcome window, the plugin installed, one request answered from Yaap in the terminal and one in the Claude app); the release, the site and the update feed's signature still check out; and no issue is open that stops a request or answers for the user. Otherwise on Tue Jan 12, 2027. |
| **Update proof** | Mon Dec 21 | 1.0 installs through Sparkle over the maintainer's own 0.9.0, before the announcement. The beta opened Dec 18 with no invited testers (they're to come on their own), so this replaces 0.9.1 reaching testers. |
| **M4 macOS 1.0** | Tue Dec 22 (or Tue Jan 12) | Testers' top complaints fixed, 1.0 released, and posted on Show HN, r/ClaudeAI and Product Hunt. |
| **M5 Windows beta** | late Jan 2027 | Phase 4: the same panel on Windows, signed, through winget. |

### macOS 1.0 scope

In 1.0:
- Everything in Phase 1.
- Previews you can trust: an edit as a syntax-highlighted diff, an MCP tool with its arguments, and the project and session on each card. Built Nov 29, with every kind Claude asks about: notebook cells, reading outside the project, web searches and plans (Keep planning / Approve), recorded from Claude Code 2.1.332.
- The panel snaps to a screen corner, chosen by dragging or in settings. Built Nov 29: throw it toward a corner or pick one in settings, and tuck it into the side to see what's under it.
- A small settings window: position, sound, launch at login. Built Nov 29, with Show Even in the App That Asked, the ⌃⌥Y shortcut and update checks too.
- An optional sound when a card arrives. Built Nov 29: off by default, a quiet system sound, at most once every 2 s, and never for a card that waits in the app that asked.
- Questions in the terminal, through the `PermissionRequest` Claude sends while its question screen shows (done in Sprint 1).
- The panel stays out of the way while you're in the app that asked: Claude's own prompt is in front of you there. The card waits (the menu bar counts it) and shows when you switch to another app. By app: reported in daily use and built the same day, Nov 29. A setting shows it everywhere.
- Each card says who is asking and from where: project, git branch, session title, app, and how long it has waited. Built Nov 29: the branch comes from the project's `.git/HEAD` (worktrees too), the title from the end of the session's transcript.
- Accessibility: VoiceOver labels, Reduce Motion, Increase Contrast, keyboard-only use. Built Nov 29: each card is a sentence VoiceOver announces as it comes to the front, ⌃⌥Y or Show panel gives the panel the keys, Increase Contrast strengthens hairlines, and Reduce Motion places instead of moving.
- A signed and notarized DMG, Sparkle updates, and a Homebrew cask in our own tap. Sparkle is built in (Nov 29): it asks before checking, installs only updates signed with the maintainer's key, and never relaunches while a card waits; the feed comes from release.sh. 0.9.0 (build 2) is signed with the Developer ID (team 7HGD47YPM8, made Dec 8), notarized and stapled (Dec 9): Gatekeeper says `accepted, source=Notarized Developer ID`, and release.sh wrote its feed signed with the update key. An update arriving through Sparkle can only be shown once a second version exists.

After 1.0:
- The session list (working / waiting / done).
- The compact pill that expands into a card, unless Sprint 2 has room for it.
- Jump to the session's exact terminal tab.
- Keeping the panel out of the way by the exact terminal tab rather than by app (moved out of 1.0 on Dec 4). Yaap would have to ask the terminal which tab is in front, so macOS would ask you to let Yaap control iTerm or Terminal, and the Desktop app, Ghostty, Warp and VS Code can't tell Yaap at all. Until then, **Show panel** in the menu brings a waiting card up in the app that asked. Built together with jumping to the tab, which needs the same permission.
- The official Homebrew cask, once the repo is notable enough to be accepted.

### Sprints

| Sprint | Dates | Goal | The maintainer's part |
|---|---|---|---|
| 1 | Nov 30 – Dec 6 | **Daily driver.** Use Yaap all week and fix what gets in the way. Record the four things to watch (answering in Claude, questions in the terminal, the 1 h timeout, VS Code), and take terminal questions without ever holding Claude back. Spend an afternoon with Redlight Greenlight, ClaudeNotch and CC Gate: in the desktop app, with a question in the terminal, and whether they steal focus. | Developer ID certificate and notary profile ([RELEASING.md](macos/RELEASING.md)). Buy the domain. Choose the tip page. Fix GitHub billing. |
| 2 | Dec 7 – 13 | **Beta build.** The app side of the 1.0 scope: previews, position and settings, sound, accessibility. Then Sparkle, and a signed, notarized 0.9. | Make Sparkle's update-signing key (it stays in your keychain). Try 0.9 from the DMG in a clean user account. Line up 5–10 testers. |
| 3 | Dec 14 – 20 | **Public beta.** Go public on Monday ([Going public](#going-public)). Put the site on its domain and 0.9 on GitHub Releases, and let testers come on their own (opened Dec 18; no invitations). Fix complaints as they come. Sun 20: go or no-go; Mon 21: 1.0 through Sparkle over 0.9.0. | Run `scripts/go-public.sh` and the commands it prints: the repository, private vulnerability reporting, the Cloudflare secrets. Check Anthropic's current trademark terms. |
| 4 | Dec 21 – 27 | **Launch.** Monday: 1.0, with the top complaints fixed. Tuesday: Show HN, r/ClaudeAI and Product Hunt. Then answer feedback. | Post the launch threads and answer the comments. |
| 5 | Dec 28 – Jan 3 | **After launch.** Fixes from the launch, shipped as 1.0.x; start the session list. | |
| 6–8 | Jan 4 – 24 | **Windows** (Phase 4): the bridge on a named pipe, the WinUI 3 app, then signing and winget. | A Windows signing account (SignPath or Azure Trusted Signing). |

### The website

The site is built ([site/](site/)): home, tour (live demos), pricing (free, Pro later), install, privacy and changelog. It runs on Cloudflare, as an assets-only Worker ([`cloudflare.config.ts`](cloudflare.config.ts), [site/README.md](site/README.md), Publishing), and can go live on its domain before the repository does; [`.github/workflows/site.yml`](.github/workflows/site.yml) deploys it from `main` once the repository has the Cloudflare secrets. Its links already lead to the public repository and it carries the beta note (Nov 29). It is live on getyaap.com, with `og:image` as an absolute URL, and asks search engines to skip it until the repository is public. Before the launch (Sprint 4), it gets the demo GIF, the tip link, and 1.0 wording.

### Risks

- ~~**The Developer ID by Dec 12.**~~ Done Dec 8; 0.9 notarized Dec 9. Apple's notary service answered 403 ("a required agreement is missing") for about half a day after the updated Program License Agreement was accepted, until its systems caught up: allow for that after any renewal.
- **Christmas.** Attention drops from Dec 23, so the launch is on Tuesday Dec 22, and the beta gets only a week. If testers find something serious, the launch moves to early January rather than shipping it.
- **Claude Code updates.** A release that changes how hooks behave can break Yaap; the fixtures and failing open limit the damage. Re-check each Claude Code update during the beta. Last checked Dec 19 against 2.1.353, the latest and 17 releases after Phase 0's 2.1.332, with the released plugin and bridge in a terminal on Linux: an Allow and a question's answer from Yaap reach Claude, and Yes or No in Claude's own prompt withdraws the card (No ends the hook). Requests now also carry `model` and `context_window` (2.1.345), which Yaap ignores. 2.1.339 warns that hooks which edit a tool's input after auto mode's safety check will change, and answering a question is such an edit, so re-check questions with each update. On Dec 4 (2.1.336), both plugins' scripts moved out of `bin/`, which Claude Code puts on Claude's PATH.
- **CI.** Actions is blocked on billing in the private repo, so run the tests locally until the public repo, where standard runners (macOS included) should be free.

## Decisions

| | Decision |
|---|---|
| Name | **Yaap**. Homebrew cask name `yaap` is free. A **custom domain from the beta on**, `getyaap.com`, bought Nov 29 through Cloudflare Registrar so Cloudflare holds its DNS. |
| Site hosting | **Cloudflare**, Workers static assets, deployed with the `cf` CLI (Nov 29). Chosen over GitHub Pages: the maintainer's other sites run there, it works before the repository is public, and it serves headers (a strict Content-Security-Policy), a real 404 and private files left out. |
| Release plan | **Public beta since Fri Dec 18, 2026** (planned Dec 14): public but not announced, no waitlist and, from Dec 18, no invitations, so testers come on their own. Yaap is free, open source and talks to nothing, so there's nothing to gate. **Go / no-go on Sun Dec 20** (Milestones): macOS 1.0 and the announcement on **Tue Dec 22** if it's a go, otherwise **Tue Jan 12, 2027**. Windows after. One-week sprints: see [Roadmap](#roadmap). |
| Scope | **Claude Code only**: terminal, VS Code extension, and the Claude desktop app's Code tab. Not regular Claude chat or Cowork, which have no hook API. |
| UI | **A native app per OS**: SwiftUI + AppKit on macOS, WinUI 3 (C#) on Windows. |
| Bridge | **Rust**, one binary for both OSes. |
| License and price | **Free and open source (MIT)**, with an optional tip on the site. A one-time **Yaap Pro** may come later ([Later: Yaap Pro](#later-yaap-pro)); approving and answering stay free. |
| macOS distribution | Developer ID signed and notarized, DMG + Homebrew cask, Sparkle updates. The Apple Developer Program membership had lapsed: re-enrolling Dec 1, 2026. Sparkle's update key was made Nov 29. |
| Minimum macOS | **14 Sonoma**. The panel is a solid surface, the same on every version (design/README.md, locked Nov 29). |

## Why Yaap (positioning)

**The field is crowded.** Checked on Nov 28, 2026, from the web and Product Hunt; none of these has been tried yet:

| App | Platform | Price | What it claims |
|---|---|---|---|
| [Redlight Greenlight](https://www.producthunt.com/products/redlight-greenlight-for-claude-code) | macOS | paid | Floating overlay, keyboard shortcuts, a queue. Product Hunt, Jan 2026 |
| [ClaudeNotch](https://rawsun007.github.io/claude-notch/) | macOS 13+, notch | free for personal use | Permissions, questions and notifications, with diffs |
| [Code Island](https://rifqiakrm.github.io/code-island/) | macOS 14+, notch | free, GPLv3 | Permissions, questions, jump to the terminal; 17 agents |
| [Vibe Island](https://vibeisland.app/claude-code/) | macOS, notch | paid, one-time | Edits, shell commands and MCP calls |
| [Vibe Notch](https://formulae.brew.sh/cask/vibe-notch) | macOS 15+, notch | open source | Approve and deny; hooks and a Unix socket |
| CC Gate, Nudge, Checkpoint | macOS menu bar | open source | Approve and deny; CC Gate adds auto-accept tiers |
| [Pester](https://github.com/BryanRonad/pester) | Windows tray | open source | A topmost popup: approve, deny, always allow |
| Greenlight, Clair, Okan | iPhone, Android watch, Chrome | various | Approve from your phone, wrist or browser |

Approving from outside the terminal, a queue, diffs, answering questions and even Windows are all taken by someone. So Yaap leads with **how it behaves**, which a feature list doesn't show:

1. **It works where you run Claude Code.** That means the terminal, the Claude desktop app's Code tab and VS Code, and the first answer wins in each. None of the apps found mentions the desktop app.
2. **It never holds Claude back.** In the terminal Claude waits for a question hook and shows nothing meanwhile, so answering questions the obvious way freezes the terminal (Sprint 1). Yaap takes them from the request Claude sends while its own question screen shows. If Yaap isn't running, Claude asks as usual.
3. **It never approves on its own.** There is no auto-accept and no global approve key. Buttons wake up 0.4 s after a card appears, and "always allow" offers only Claude's own suggestions, in exact words. Several of the apps above sell auto-accept.
4. **One app for Mac and Windows**, native on both. Only Pester covers Windows today.
5. **Previews you can trust:** the full command, edits as a syntax-highlighted diff, an MCP tool with its arguments, and the project and session on each card.
6. **Free, open source (MIT), local only, signed and notarized.** It talks to nothing.
7. **Polish:** a panel that never steals focus, a calm solid look, motion, sound and accessibility.

Points 1 and 2 are claims about other apps, so check them hands-on before the launch says them (Sprint 1). The launch posts need a one-paragraph answer to "how is this different from X?".

## How it works

```
Claude Code session (terminal · VS Code · Desktop Code tab)
   │ hook: PermissionRequest (a permission, or a question)
   ▼
yaap-bridge ──Unix socket / named pipe──▶ Yaap app (menu bar + floating panel)
   ▲                                              │ you click Allow / Deny / answer
   └─────────── decision JSON ◀───────────────────┘
```

- **Plugin** ([plugin/](plugin/)). This repo doubles as a Claude Code plugin marketplace. Users run `/plugin install yaap --marketplace cesarvenzac/yaap`, which registers the hooks. Nobody edits `settings.json` by hand, and uninstalling is clean.
- **Bridge** ([bridge/](bridge/)). A tiny Rust binary that the hook runs. It reads the hook JSON from stdin, asks the app, waits, and prints the decision. The app ships the bridge inside itself. The plugin calls it through a shim that exits quietly when the app isn't installed.
- **App** ([macos/](macos/), later [windows/](windows/)). It shows requests and sends back your answer.
- **Protocol** ([protocol/](protocol/)). The messages between bridge and app, plus real recorded hook payloads used as test fixtures.

**Why a command bridge rather than an `http` hook:** HTTP hooks exist and would remove the binary. But the docs don't say a failed HTTP `PermissionRequest` falls back to the normal prompt, a fixed port can clash, and a socket only your user can open gives access control for free. We revisit this after the spike.

## Behaviour and safety rules

1. **The panel can never block Claude.** If the app isn't running or can't be reached, the bridge exits in milliseconds with no output and Claude shows its own prompt.
2. **First answer wins, everywhere.** In both the terminal and the Desktop app, Claude shows its own prompt at once and never waits for Yaap (Phase 0). The panel is simply an extra place to answer, so no terminal-specific routing is needed.
3. **Yaap clears answered cards itself.** Claude doesn't cancel the hook when you answer in Claude (Phase 0), so a card would otherwise stay. The app withdraws a card when its session moves on and tells the bridge to exit without a decision. A session has moved on when a later hook event arrives for the same `session_id` (`PostToolUse`, the next `PreToolUse`, `Stop`, `SessionEnd`) or the Claude process (`CLAUDE_PID`) exits. Late answers are harmless anyway: Claude ignores them.
4. **Never approves on its own.** There is no auto-approve mode. "Always allow" only offers the `addRules` suggestions Claude Code sends (`permission_suggestions`), worded exactly: for a shell command that is the exact command, in this project. Mode switches (`setMode`) are not offered, because the Desktop app ignores them when they come from a hook (Phase 0).
5. **No accidental clicks.** Buttons only become clickable about 0.4 s after a card appears. Keyboard shortcuts work only while the panel has focus, and there is no global "approve" hotkey.
6. **Local only.** No network listener and no telemetry. The socket lives in a user-only folder and the app checks the peer's user ID. Builds are open source, signed and notarized.

## Tech stack

| | macOS (v1) | Windows (v2) |
|---|---|---|
| UI | SwiftUI + AppKit `NSPanel` | WinUI 3 / C# |
| Floats without stealing focus | non-activating panel, on all Spaces and over full-screen apps | topmost `WS_EX_NOACTIVATE` tool window |
| Look | solid surface, no glass ([design/](design/README.md)) | solid surface, Mica optional behind the window |
| Bridge transport | Unix domain socket | named pipe |
| Bridge | Rust | same binary, Windows build |
| Updates | Sparkle | Velopack or winget |
| Signing | Developer ID + notarization | SignPath (free for open source) or Azure Trusted Signing |
| Install | DMG + Homebrew cask | winget + installer |
| Launch at login | `SMAppService` | startup task |

**Why native per OS:** the hard parts are OS-specific in any framework, namely a panel that floats without stealing focus, and native window behaviour (Spaces, full screen, focus). The UI itself is small (panel, settings, onboarding). Two native UIs cost less than fighting a cross-platform layer, and they look right. Shared across OSes: protocol, bridge, plugin, fixtures and design.

## Repo layout

```
.claude-plugin/marketplace.json   the repo as a plugin marketplace
plugin/      the Yaap Claude Code plugin (Phase 1)
bridge/      yaap-bridge, Rust (Phase 1)
protocol/    bridge ↔ app messages + recorded hook payload fixtures
macos/       the macOS app, Xcode project (Phase 1–3)
windows/     the Windows app (Phase 4)
site/        landing page (Phase 3)
spike/       Phase 0 test kit
```

## Phases

### Phase 0: spike ✅
Done on Nov 28, 2026. See [Phase 0 results](#phase-0-results-nov-28-2026) and [spike/README.md](spike/README.md).

### Phase 1: working core
- ✅ **Protocol v1** ([protocol/README.md](protocol/README.md)), including the rules for when a card goes away.
- ✅ **`yaap-bridge`** (Rust, [bridge/](bridge/)): requests, answers, session events with private fields stripped, host detection from the environment, and "always allow" limited to Claude's own `addRules` suggestions. Questions come from `PreToolUse` in the Desktop app and from `PermissionRequest` in the terminal (Sprint 1). It fails open everywhere.
- ✅ **`yaap` plugin** ([plugin/](plugin/)): permission and question hooks with a 1 h timeout, plus session events (`PostToolUse`, `PostToolUseFailure`, `UserPromptSubmit`, `Stop`, `StopFailure`, `Notification`, `SessionStart`, `SessionEnd`).
- ✅ **`yaap-dev-app`**: a terminal stand-in for the app and the reference for its behaviour.
- ✅ **Tests and CI:** 46 Rust tests plus the shim and spike tests, on macOS and Linux. Checked end to end with a real Claude Code CLI: allow and deny through the plugin, and every session event arriving. Overhead is about 1.5 ms per hook.
- ✅ **Shared test vectors** ([protocol/vectors/](protocol/vectors/)) for card withdrawal and always-allow wording, so the Swift app is checked against the same cases as the Rust reference.
- ✅ **A plain macOS app** (SwiftUI + AppKit, [macos/](macos/); how to build and try it is in [macos/README.md](macos/README.md)): menu-bar icon and a floating, non-activating panel. It handles Allow / Deny / always-allow, answers questions, queues cards, and withdraws them following `cards.rs`. It links the bundled bridge into `~/Library/Application Support/Yaap/bin/`, and passes the Desktop app's internal tools (`mcp__ccd_*`) back to Claude (protocol rule 7). YaapCore runs the shared vectors and fixtures; integration tests drive the app's socket server with the real bridge; CI runs both on pull requests that touch them.
- ✅ **Checks on a Mac** (Nov 28, 2026), with the plugin installed: the seven manual checks in [macos/README.md](macos/README.md#done-when) passed. Yaap's log shows Allow from the panel, Answer in Claude, and a question answered from the panel in the Desktop app; through the real bridge (`macos/scripts/demo.sh`), every kind of answer works with real clicks. Still to watch in daily use (the app's log records each card's app, how it ended, and how long it waited; since Sprint 1 it is kept on disk: `macos/scripts/cards-log.sh`):
  - **What Claude does with the hook when you answer in its own prompt.** In the terminal (CLI 2.1.332, Nov 28): Claude keeps the hook waiting, and Yaap withdraws the card when `PostToolUse` arrives (4.7 s in), so rule 3 stands. In the Desktop app one hook ended by itself 7 s in; the log will show whether that happens again (`its bridge went away`).
  - ✅ **Questions in the Desktop app, answered there** (reported and fixed Nov 29): with a question card waiting in Yaap, answering in the Desktop app instead left its Approve button loading: Desktop now waits for the `PreToolUse` question hook, as the terminal does. Yaap's log showed Desktop sending a `PermissionRequest` for the question right after that hook, and a test in the Desktop app showed an answer to it from Yaap goes through. So Yaap takes questions only from `PermissionRequest` now, everywhere, and plugin 0.1.1 drops the `PreToolUse` hook (protocol rule 6).
  - ✅ **Questions in the terminal** (Nov 28): Claude **waits** for the `PreToolUse` question hook and shows only "running PreToolUse hook", so taking questions there would freeze the terminal. But it then sends a `PermissionRequest` for `AskUserQuestion` while its own question screen shows, and answering that with `updatedInput` works (Claude's screen closes by itself). Yaap now takes terminal questions that way, so the first answer wins, and the stray permission card that request used to make is gone.
  - ✅ **The 1 h timeout** (Nov 29, CLI 2.1.332 in a pseudo-terminal, with the hook's timeout cut to 20 s): when the timeout runs out, Claude stops the hook without a word on screen (its debug log says `timed out after 20000ms`), Yaap withdraws the card ("its bridge went away"), and Claude's own prompt stays and still works. So a card left for an hour quietly leaves Yaap, and the request keeps waiting in Claude.
  - ✅ **VS Code, tested in Cursor** (Nov 29): the Claude Code extension runs the same hooks (`CLAUDE_CODE_ENTRYPOINT=claude-vscode`, Cursor's bundle ID). A command and a question answered in Yaap went through; a question answered in Cursor ran at once and its card left Yaap, so the extension doesn't wait for Yaap. Cards now say "Answer in Cursor": the bridge names the editor from its bundle ID before falling back to "VS Code" (`app_name`). The panel waits while Cursor is in front.
  - ✅ **Saying No in Claude's own prompt** (Dec 4, CLI 2.1.336 in a pseudo-terminal on Linux): No is Esc, which interrupts the turn, and Claude ends the waiting hook at once, so Yaap withdraws the card about 40 ms later ("its bridge went away"). `Stop` doesn't fire after an interrupt. Since 2.1.335 an `Interrupt` hook event fires too (`source: user`, `reason: permission_denied`, `via: terminal`); Yaap doesn't need it in the terminal. Still to check on the Mac: No in the Desktop app and in Cursor. If a card stays there, Yaap should withdraw it on `Interrupt`.
  - **Fewer requests reach Yaap.** CLI 2.1.332 has an `auto` permission mode that approves safe commands by itself (a `touch` ran without asking, in the project and in `/tmp`), and it acts as the default here. Only what Claude still asks about becomes a card. Worth knowing for the launch copy: Yaap is for the requests that remain.

**Done when:** you have used it every day for a week without it getting in the way.

### Phase 2: polish
- ✅ **The panel in a screen corner** (Nov 29): throw it toward one or pick one in settings, and tuck it into the side ([design/README.md](design/README.md), "Where the panel sits"). The design lives in `design/`, not Figma. The compact pill that expands into a card comes after 1.0.
- ✅ **Previews** (Nov 29): full command, syntax-highlighted diff, MCP tool and arguments, and the project, git branch, session title, app and wait on each card.
- ✅ A question UI with options, multi-select, and an "Other" field (Nov 28).
- ✅ Menu-bar icon with a count (Nov 28). The session list (working / waiting / done) from `SessionStart`, `Stop`, `SessionEnd` and `Notification` comes after 1.0.
- Onboarding (install the plugin, send a test request), settings, launch at login, an optional sound.
  - ✅ **Welcome window and launch at login.** Shown on first launch and from "Welcome…" in the menu: it finds `claude` through your login shell's PATH, says whether the plugin is installed (`claude plugin list --json`), shows the two plugin commands with Copy buttons and a "Run them for me" button that prints exactly what ran, and sends a test request through the real bridge (nothing reaches Claude). Launch at login (`SMAppService.mainApp`) is in the menu and the window, off by default.
  - ✅ **Settings and sound** (Nov 29): a settings window (⌘,) with the corner, the sound, Show Even in the App That Asked, the ⌃⌥Y shortcut, launch at login and update checks. Changes apply at once. The sound is off by default.
- ✅ Accessibility (Nov 29): VoiceOver, Reduce Motion, Increase Contrast, keyboard-only use. Light and dark.

**Done when:** 5–10 outside testers have used a GitHub pre-release and the top complaints are fixed.

### Phase 3: macOS launch
- ✅ Icon: the **ツ** smiley (the face in `¯\_(ツ)_/¯`), blue on a light grey tile, flat; ツ in the menu bar with the waiting count. See [brand/README.md](brand/README.md). The dog mascot idea was dropped after several rounds.
- Notarized DMG, Sparkle updates, Homebrew cask. The DMG is scripted ([macos/scripts/release.sh](macos/scripts/release.sh), steps in [macos/RELEASING.md](macos/RELEASING.md)): ad hoc today, signed and notarized once the Developer ID certificate is on the Mac. The cask is drafted ([macos/packaging/yaap.rb](macos/packaging/yaap.rb)). Sparkle is built in, and release.sh writes its signed feed with each version's notes.
- README (written, with a card screenshot; the demo GIF is still to make), [`SECURITY.md`](SECURITY.md) describing the trust model (written), landing page (built: [site/](site/); live on getyaap.com since Nov 29, hidden from search engines until the repository is public).
- Go public ([Going public](#going-public)).
- Launch on Show HN, r/ClaudeAI and Product Hunt.

### Phase 4: Windows
- Bridge over a named pipe.
- WinUI 3 app: topmost no-activate window, Mica, tray icon.
- Test hooks under both Git Bash and PowerShell, because Claude Code on Windows can run hooks in either. Use exec form for the `.exe`.
- Signing and winget.

### Later: Yaap Pro
Only once the free version is solid and people ask for more. A one-time purchase (about $9–12, one licence for Mac and Windows), sold directly through a merchant of record (Paddle or Lemon Squeezy) that handles VAT; the Mac App Store's sandbox would break the socket and the bridge link. Approving and answering stay free forever: Pro adds extras, it never takes anything away. Ideas: a searchable history of what you approved, saved rule presets, sounds, team policies. Any licence check stays offline (signed keys), so "talks to nothing" stays true.

## Going public
The repo is private while we build. When the public beta starts (Mon Dec 14, 2026) it becomes a **fresh public repository** made from one squashed commit authored by the maintainer; this private repo stays as the archive. That is cleaner than rewriting history in place, which would change every commit on every branch and break open pull requests.

**[`scripts/go-public.sh`](scripts/go-public.sh) makes it** (Nov 29). It squashes `origin/main` into one commit in a new folder (`yaap-public`, next to this one) and refuses if the tree holds anything personal or secret: a home folder or an ID that isn't a placeholder, an email address, a key or token, a certificate, a stray file, or a file over 5 MB, images' metadata included. Then it runs every test in the copy, as a fresh clone would, the app built from nothing. It publishes nothing: it ends with the commands that do. Dry-run it any time; it leaves this repository alone. On the day:

1. `scripts/go-public.sh --domain <the domain>`.
2. The commands it prints, in order: rename this repository to `yaap-archive` and point this checkout's `origin` at it, so the public one can be `cesarvenzac/yaap` (the plugin commands, the welcome window, the README, the site, the cask and the update feed all use that name). Create it from the new folder, turn on private vulnerability reporting, and give it the Cloudflare secrets so it deploys the site.
3. Publish 0.9 there ([RELEASING.md](macos/RELEASING.md)).
4. Swap the folders, so work goes on in the same place, now the public repository's checkout.

### On the day (Dec 14)

In this order, on the maintainer's Mac, from the private checkout:

1. **Search engines in, Download on.** On main: take `X-Robots-Tag: noindex` out of `site/_headers`, and set `PUBLIC` to `true` in `site/assets/js/common.js`, so the public copy starts with both. Until then every Download says "Coming 14 December" and the GitHub links stay on the site, since the repository is private (Dec 10). Don't deploy yet: those links lead to the public repository and its release, which don't exist until steps 3 and 4.
2. **`scripts/go-public.sh --domain getyaap.com`.** It squashes main, refuses anything personal, and runs every test in the copy, the app built from nothing (a few minutes). Read its "Before the launch" warnings: the tip link may still be empty, which is fine for the beta.
3. **The commands it prints, 1 to 4:** rename this repository to `yaap-archive`, create `cesarvenzac/yaap` from the copy, turn on private vulnerability reporting, and give it `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`, but run `site.yml` only after step 4, so no Download leads to a release that isn't there yet. That deploys the site without `noindex`, with Download on.
4. **Publish 0.9** on the public repository ([RELEASING.md](macos/RELEASING.md), step 6, `--repo cesarvenzac/yaap`), with `Yaap.dmg`, `Yaap-0.9.0.dmg` and `appcast.xml` from `macos/dist/`. Not a pre-release: the app reads the feed from the latest release.
5. **Check it as a stranger would:** getyaap.com's Download gives the DMG (`curl -sIL https://github.com/cesarvenzac/yaap/releases/latest/download/Yaap.dmg` ends in 200), it opens without a warning, the README's two plugin commands (`claude plugin marketplace add cesarvenzac/yaap`, `claude plugin install yaap@yaap --scope user`) work in a fresh Claude Code, and the response headers no longer carry `noindex`.
6. **Swap the folders** (the script's last command), then **invite the testers**.

Before that:

- [x] `LICENSE` (MIT) at the root, and the About box text matching it.
- [x] `SECURITY.md`: the trust model (local only, never answers without a click, signed builds).
- [x] The contact for reporting a vulnerability: GitHub's private vulnerability reporting, linked from `SECURITY.md`. go-public.sh prints the command that turns it on.
- [x] A public README with the icon, a screenshot of a real card (`docs/`, from the snapshot tests), install steps and the disclaimer.
- [x] Nothing personal in the tree. Nov 28, 2026: fixtures use `/Users/you` and placeholder IDs; the spike's commands are test ones (`touch made-by-yaap.txt`). Since Nov 29, go-public.sh checks it on every run. History wasn't scrubbed: the public repository starts from one squashed commit.
- [x] The site's links lead to the public repository (the DMG, the source, the vulnerability report form), so they go live with it, and Cloudflare serves `site/` ([`.github/workflows/site.yml`](.github/workflows/site.yml) deploys it; Nov 29).
- [x] The domain: getyaap.com, bought through Cloudflare Registrar, in `domains` in `cloudflare.config.ts`, with `og:image` as an absolute URL; www.getyaap.com redirects to it (a zone redirect rule). The site is live there since Nov 29.
- [x] A demo GIF in the README (`docs/demo.gif`, Dec 2), and a 16:9 cut for launch posts (`brand/out/demo-launch.mp4`).
- [ ] The tip link (README and `LINKS.tip` in `site/assets/js/common.js`).
- [x] On the day: take `X-Robots-Tag: noindex` out of `site/_headers` and deploy, so search engines can list the site (it's live on getyaap.com since Nov 29, hidden from them while its links lead to the private repository).
- [ ] Choose the email on the public commit: git's own (the default), or GitHub's private noreply address (`--email`).

## Phase 0 results (Nov 28, 2026)

Tested on macOS in iTerm 3.7.9 and the Claude desktop app's Code tab (Claude Code 2.1.331; CLI 2.1.332), plus a headless CLI run on Linux. Details: [spike/README.md](spike/README.md).

| Question | Answer | What it changes |
|---|---|---|
| Do plugin hooks load everywhere? | Yes. One user-scope plugin, installed from the terminal, loads in the terminal and the Desktop Code tab. | Installing stays a single `/plugin install`. |
| Does Claude wait for the hook? | No. Its own prompt shows at once, and the first answer wins. | No terminal routing; Yaap is an extra place to answer. |
| Does Claude cancel the hook when you answer in Claude? | No. The hook runs until it decides or times out. | Yaap must withdraw answered cards itself (rule 3). |
| Can the hook allow or deny? | Yes, and Claude's own prompt closes by itself. | The core idea works. |
| Can the hook answer Claude's questions? | Yes, through `PreToolUse` with `updatedInput.answers`, single and multi-select. No `PermissionRequest` fires for questions. (Since then, Claude waits for that hook and sends a `PermissionRequest` for questions; Yaap answers that one: protocol rule 6.) | Questions ship in v1. |
| Does "always allow" work? | `addRules` yes: saved to the project's `.claude/settings.local.json`, exact command only. `setMode` is ignored by the Desktop app. | Offer rules only, worded precisely. |
| Which app is the session in? | From the environment: `CLAUDE_CODE_ENTRYPOINT` (`cli` or `claude-desktop`), `__CFBundleIdentifier`, `TERM_PROGRAM`, `ITERM_SESSION_ID`. From the parent chain: the outermost `.app` (Desktop runs its own Claude Code as a nested `claude.app`). | "Jump to session" can target the exact iTerm tab. |
| Timing | `Notification permission_prompt` 6 s after a request (none if answered sooner); `idle_prompt` 60 s after `Stop`. In auto mode no `PermissionRequest` fires at all. | Drives the sound/badge and the session list's "done" state. |

**Still open, for Phase 1:** what fires when you Deny in Claude, two requests at once, what happens when the hook times out, VS Code, and the popup and questions in the terminal.

## Branding rules

- **Never** put "Claude", "Claude Code" or "Anthropic" in the product name, bundle ID, icon or logo. Don't use the Claude logo or anything that looks like it, and don't suggest Anthropic made or endorses Yaap.
- Saying "works with Claude Code" in descriptions is fine.
- Every public page carries: *Yaap is an independent project, not made or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic, PBC.*
- The Claude Code terms on names were found through a mirror. Check the current text on anthropic.com before launch.

## Facts from the docs we rely on

These come from the hooks docs as of November 2026. Phase 0 confirmed the output formats, the question answers and plugin hooks; the 600 s timeout and the Windows facts are still untested.

- `PermissionRequest` output: `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"|"deny", ...}}}`. `allow` may carry `updatedInput` and `updatedPermissions`; `deny` may carry `message` and `interrupt`.
- Command and HTTP hooks have a default timeout of 600 s, configurable per hook with `timeout`.
- `AskUserQuestion` answers can go through `PreToolUse` (`permissionDecision: "allow"`) or `PermissionRequest` (`behavior: "allow"`), each with `updatedInput`: the original `questions` and an `answers` map keyed by question text. Yaap uses `PermissionRequest` (protocol rule 6).
- Plugins ship hooks in `hooks/hooks.json` and use `${CLAUDE_PLUGIN_ROOT}`. Install with `/plugin marketplace add owner/repo`, then `/plugin install name@marketplace`.
- On Windows, command hooks run in Git Bash, or PowerShell if Git Bash is missing (`shell` field). Exec form (`command` + `args`) skips the shell.

References: [hooks](https://code.claude.com/docs/en/hooks) · [plugins reference](https://code.claude.com/docs/en/plugins-reference) · [channels](https://code.claude.com/docs/en/channels) (possible later route for permission relay) · [Anthropic trademark guidelines](https://www.anthropic.com/legal/trademark-guidelines)
