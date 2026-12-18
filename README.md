<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/banner-dark.png">
  <img src="docs/banner-light.png" alt="Yaap: approve Claude Code's requests and answer its questions from a small panel, over any app">
</picture>

<p align="center">
  <b>One glance. One answer.</b> Yaap (Your Agent's Approval Panel) shows Claude Code's permission requests and questions in a small floating panel, so you answer without leaving the app you're in.
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#how-it-works">How it works</a> · <a href="#privacy">Privacy</a> · <a href="SECURITY.md">Security</a> · <a href="#support-yaap">Leave a tip</a>
</p>

<p align="center">
  <img src="docs/demo.gif" width="640" alt="Yaap's panel in the corner of a Mac desktop answering Claude Code: it allows a test command and an edit, answers three questions, and the menu bar's count goes from 3 to none.">
</p>

## What it does

- **Answer from any app.** The panel floats over every app and every Space, full screen included. It never takes focus from what you're typing.
- **See what you approve.** The full command, the exact edit, the address, or the tool and its input, before you click anything.
- **Questions too.** When Claude asks you to choose, pick an option, several, or type your own answer, in the terminal and the Claude desktop app alike.
- **One queue for every session.** Requests from all your projects line up in one place, each labelled with its project and the app it came from.
- **Never in Claude's way.** Claude still shows its own prompt, and whichever you answer first wins. If Yaap isn't running, nothing changes.
- **No accidental clicks.** Buttons wake up 0.4 seconds after a card appears, and there's no global shortcut. Yaap never answers for you.

Works with Claude Code in the terminal, in the Claude desktop app's Code tab, and in VS Code or Cursor through the Claude Code extension. Yaap is for macOS today; a Windows app comes after the Mac release.

## Install

You need macOS 14 Sonoma or later, on Apple silicon or Intel.

1. **Get the app.** Download [Yaap.dmg](https://github.com/cesarvenzac/yaap/releases/latest/download/Yaap.dmg), open the disk image and drag Yaap to Applications. Then open it: its face shows up in your menu bar.
2. **Add the plugin to Claude Code.** In a terminal, once:

   ```bash
   claude plugin marketplace add cesarvenzac/yaap
   ```

   ```bash
   claude plugin install yaap@yaap --scope user
   ```

   User scope, so it works in every project and in the Claude desktop app. Without the Yaap app, the plugin does nothing. Or skip the terminal: the window Yaap opens the first time runs these two commands when you click **Run them for me**.

To remove Yaap, uninstall the plugin (`claude plugin uninstall yaap@yaap`) and drag Yaap to the Trash.

## How it works

```
Claude Code session (terminal · Desktop Code tab)
   │ hook: PermissionRequest (a permission, or a question)
   ▼
yaap-bridge ──Unix socket──▶ Yaap app (menu bar + floating panel)
   ▲                                   │ you click Allow, Deny, or answer
   └───────── your decision ◀──────────┘
```

1. **Claude Code asks.** The plugin's hook runs `yaap-bridge`, a small program that ships inside the app. It passes the request to the app over a socket on your Mac, and waits.
2. **Yaap shows a card** in the floating panel. The menu bar shows how many are waiting.
3. **You click.** The bridge hands your answer back to Claude Code, which carries on. Answered in Claude instead? Yaap sees the session move on and removes the card.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/card-dark.png">
    <img src="docs/card-light.png" width="420" alt="A Yaap card: Claude wants to run a git command. It shows the full command, an option to always allow it in this project, and Deny and Allow buttons.">
  </picture>
</p>

The messages and rules are in [protocol/README.md](protocol/README.md).

## Privacy

Yaap sees what Claude wants to do, so it keeps that to itself.

- **Offline by default.** Yaap opens no port and sends nothing about you. The only thing it fetches is its update feed, and only once you've allowed update checks.
- **No account, no tracking.** No analytics in the app. The website counts its visits with Deisk, with no cookie and nothing that tells you apart ([privacy](https://getyaap.com/privacy)).
- **Only you can reach it.** It listens on a socket that only your user account can open, and checks who connects.
- **Only what it needs.** For anything but a request or a question, the bridge strips tool output, prompts and Claude's replies before the app sees them.
- **Open source and signed.** Every line is here, and every release is signed and notarized by Apple.

The full trust model, and how to report a vulnerability, are in [SECURITY.md](SECURITY.md).

## Build from source

You need Xcode, Rust and XcodeGen. [macos/README.md](macos/README.md) has the details: what to install, and how to build, test and try the app. In short, from `macos/`:

```bash
xcodegen generate
```

```bash
scripts/install.sh
```

`install.sh` builds Yaap in Release and puts it in `/Applications`.

| Folder | What |
|---|---|
| [macos/](macos/) | The Mac app (SwiftUI and AppKit), and `YaapCore`, its protocol code |
| [bridge/](bridge/) | `yaap-bridge` (Rust), which the hooks run, and `yaap-dev-app`, a terminal stand-in for the app |
| [plugin/](plugin/) | The Yaap plugin for Claude Code |
| [protocol/](protocol/) | The messages between bridge and app, shared test cases, and recorded hook payloads |
| [brand/](brand/) | The ツ mark, the colours and the icon |
| [site/](site/) | The landing page |
| [spike/](spike/) | The first experiments, and what they found |
| [windows/](windows/) | The Windows app, later |

## Contributing

Bug reports and pull requests are welcome. For anything bigger than a fix, open an issue first so we can agree on the approach.

- [PLAN.md](PLAN.md) has the goals, the decisions and the safety rules.
- Behaviour is defined once, in [protocol/README.md](protocol/README.md). A change goes into the Rust reference (`bridge/src/protocol.rs` or `cards.rs`) and its tests first, then into the app.
- No code path may approve a request or answer a question without a click.
- Run the tests before you open a pull request: `cd bridge && cargo test`, `cd macos/YaapCore && swift test`, and the rest listed in [CLAUDE.md](CLAUDE.md).

For security problems, see [SECURITY.md](SECURITY.md) instead of opening an issue.

## Support Yaap

Yaap is free and open source, and stays that way. If it saves you a few trips back to the terminal, you can leave a tip: it keeps the Apple developer account paid.

<!-- TODO before launch: the tip page's URL, the same as LINKS.tip in site/assets/js/common.js. -->
**[Leave a tip](#support-yaap)** (link coming at launch)

## License

MIT. See [LICENSE](LICENSE).

---

Yaap is an independent project, not made or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic, PBC.
