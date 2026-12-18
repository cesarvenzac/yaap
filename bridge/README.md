# bridge/

Rust code shared by two programs:

- **`yaap-bridge`** is what the plugin's hooks run. It reads the hook payload from stdin and sends it to the Yaap app over a local socket. For permission requests and questions, it waits for your answer and prints the hook output. If it can't reach the app, it exits 0 with no output and Claude Code shows its own prompt. It's about 0.5 MB and adds about 1.5 ms per hook call.
- **`yaap-dev-app`** is a terminal stand-in for the Yaap app. It shows each request as a card, sends your answer back, and withdraws cards answered in Claude. It's for development, tests, and trying the plugin before the macOS app exists. The macOS app must behave like it.

The messages and rules are in [../protocol/README.md](../protocol/README.md).

## Build and test

```bash
cargo build --release
```
```bash
cargo test
```

The tests run the real binaries: the bridge against a fake app, and the bridge with the dev app (answering, queueing, and withdrawing cards). CI runs them on macOS and Linux.

## yaap-bridge

```
yaap-bridge permission   PermissionRequest: ask the app, print its decision (a question's answers too)
yaap-bridge question     does nothing: plugin 0.1.0 runs it on PreToolUse (protocol rule 6)
yaap-bridge event        session events: tell the app, never wait, never print
yaap-bridge doctor       check the setup
yaap-bridge --version
```

Environment variables:
- `YAAP_SOCKET` sets the socket path.
- `YAAP_BRIDGE_LOG` names a file to log problems to. Logging is off by default, because hook payloads are private.

## yaap-dev-app

```
yaap-dev-app                   interactive: answer cards by typing
yaap-dev-app --auto allow      answer everything at once (allow | deny | pass)
yaap-dev-app --log FILE        also append every message to FILE (JSON lines)
yaap-dev-app --quiet-events    don't print session events
```

Commands act on the oldest card:
- `a`: allow, or answer a question (it asks you each question)
- `d`: deny
- `p`: answer in Claude instead
- `1`, `2`…: an "always allow" option
- `l`: list cards
- `q`: quit

## Try it on your Mac (before the app exists)

1. Install Rust, then open a new terminal window:
   ```bash
   curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
   ```
2. Build:
   ```bash
   cd ~/yaap && git pull && cd bridge && cargo build --release
   ```
3. Put the bridge where the plugin looks for it. The real app will do this itself.
   ```bash
   mkdir -p ~/Library/Application\ Support/Yaap/bin && ln -sf ~/yaap/bridge/target/release/yaap-bridge ~/Library/Application\ Support/Yaap/bin/yaap-bridge
   ```
4. Install the plugin:
   ```bash
   claude plugin marketplace update yaap && claude plugin install yaap@yaap --scope user
   ```
5. Start the dev app and keep its window open:
   ```bash
   ~/yaap/bridge/target/release/yaap-dev-app
   ```
6. Use Claude Code as usual, in the terminal or the Desktop app, in a mode that asks before acting. Each request shows up as a card in the dev app, and you answer with `a`, `d` or `p`. Session events scroll by as `·` lines.

While the dev app isn't running, nothing changes: Claude asks as usual.

To undo it:
```bash
claude plugin uninstall yaap@yaap
```
```bash
rm ~/Library/Application\ Support/Yaap/bin/yaap-bridge
```
