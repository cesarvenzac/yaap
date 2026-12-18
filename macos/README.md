# macos/: the Yaap app

**Status:** Phase 1. The app is built, passes its tests, and passed the manual checks under [Done when](#done-when) (results in [../PLAN.md](../PLAN.md)). The rest of this page is the brief it was built from.

The Phase 1 goal is a plain but correct app you can use every day. Looks come in Phase 2 (see [../PLAN.md](../PLAN.md)). The app's behaviour is fixed by [../protocol/README.md](../protocol/README.md). [`yaap-dev-app`](../bridge/src/bin/yaap-dev-app.rs) is a working reference: when in doubt, do what it does.

## Build, test and try it

You need Xcode, Rust with both Mac targets, and XcodeGen: see [What you need on the Mac](#what-you-need-on-the-mac).

```bash
cd macos/YaapCore && swift test
```

```bash
cd macos && xcodegen generate
```

```bash
xcodebuild -project Yaap.xcodeproj -scheme Yaap -derivedDataPath build.noindex/DerivedData test
```

```bash
scripts/install.sh
```

- `swift test` runs every case in [`protocol/vectors/`](../protocol/vectors/) and every fixture in [`protocol/fixtures/`](../protocol/fixtures/) against YaapCore.
- `xcodebuild … test` builds the app (and the bridge inside it), then runs `YaapTests`: the app's `SocketServer` and `CardStore` driven by the real bundled `yaap-bridge`.
- `scripts/install.sh` builds Yaap in Release, puts it in `/Applications` (the copy to use every day, which the plugin finds), and restarts it. Run it again to update.
- Build into `build.noindex/` as above: Spotlight skips folders named `*.noindex`, so build copies don't show up as extra Yaap apps. Starting a build copy moves the plugin's bridge link to it; open `/Applications/Yaap.app` again to move it back.
- With the app running, [`scripts/demo.sh`](scripts/demo.sh) sends sample cards through the real bridge and prints what Claude Code would get back; `scripts/demo.sh stop` withdraws them. Nothing reaches Claude.
- [`scripts/cards-log.sh`](scripts/cards-log.sh) prints what happened to the installed app's cards over the last 7 days (or `1d`, `12h`…): each one's app, how it ended (answered in Yaap, withdrawn because the session moved on, its bridge went away, Claude exited) and how long it waited. No commands, paths or content.
- [`scripts/ax-tree.swift`](scripts/ax-tree.swift) prints the running Yaap's accessibility tree, which is what VoiceOver reads (`swift scripts/ax-tree.swift`, from a terminal with Accessibility permission). The tests can't: SwiftUI builds the tree only for a real accessibility client.
- To look at the cards without the app, `TEST_RUNNER_YAAP_SNAPSHOTS=<folder>` added to the `xcodebuild … test` line renders them to PNG files, light and dark, along with the welcome window in three states and the settings window.
- The welcome window shows on the first launch only (the `welcomeShown` default); "Welcome…" in the menu opens it again. To see the first launch again: `defaults delete io.github.cesarvenzac.Yaap welcomeShown`.

### What's where

- [`YaapCore/`](YaapCore/): the protocol code, Foundation and CoreGraphics only: `JSON` (compares like `serde_json`), messages, `AlwaysAllow`, `Cards.settles`, `ToolPreview`, question answers, and what the card shows beyond the payload: `WordDiff` (an edit's changed words), `Syntax` (code colors by file type), `PlanText` (a plan's headings and lists) and `GitBranch` (read from the repository's `HEAD`, never by running git). Also the panel's rules that need no screen: `PanelVisibility` (when it waits), `PanelPlacement` (its frame in each corner, where a throw lands, the tucked frame) and `PanelMotion` (the throw's spring and Yaap's curve, solved exactly).
- [`Yaap/Engine/`](Yaap/Engine/): `SocketServer`, `CardStore`, `BridgeInstaller`. The tests compile these too.
- [`Yaap/App/`](Yaap/App/): `YaapApp` (menu bar), `PanelController` (the `NSPanel`), `PanelMover` (moves and fades it frame by frame), `PanelView` (the cards), `SettingsWindow` (the settings and the sound), `WelcomeWindow` (first-run onboarding) and `Onboarding` (finding `claude`, running the plugin commands, the test request, launch at login).
- `Yaap/AppIcon.icon` (Icon Composer: Xcode renders it for macOS 26 and writes `AppIcon.icns` for 14–15) and `Yaap/Assets.xcassets` (`MenuBarIcon`, the ツ as a template image). How they're made: [../brand/README.md](../brand/README.md).
- [`YaapTests/`](YaapTests/): integration tests, and the opt-in snapshots.
- [`scripts/`](scripts/): `build-bridge.sh` (the build phase that bundles the bridge), `install.sh`, `demo.sh`, and `release.sh` (the DMG users download: see [RELEASING.md](RELEASING.md)).
- [`packaging/yaap.rb`](packaging/yaap.rb): the Homebrew cask.

### Choices made while building it

- **The Desktop app's own tools** (`mcp__ccd_*`) are answered `pass` at once: they have their own UI there. This went into the Rust reference first ([protocol rule 7](../protocol/README.md#rules)).
- **An event that arrives just before its request** (they come on separate connections) still settles it: the store keeps the last 10 s of events and checks new requests against them with the same `settles`.
- **A session's cards are withdrawn when its `claude` process has exited**, checked every 5 s from `host.claudePid`.
- **The 0.4 s rule is enforced twice:** the buttons are disabled, and `CardStore.decide` refuses an answer for a card that isn't at the front or isn't armed yet. It also refuses an "always allow" rule Claude didn't suggest.
- **Clicking into the panel makes it key**, so Return and Escape work there. Showing a card never does.
- **The panel waits while the app that asked is in front** (`PanelVisibility.waits`, by bundle ID): `PanelController` follows `NSWorkspace.didActivateApplicationNotification`, and `CardStore.rearm` makes the buttons wait 0.4 s again whenever the panel comes into view. The log's `panel` lines say when it waits and when it shows.
- **The panel is Graphite** ([../design/README.md](../design/README.md)): a solid card on a clear window, so the window's shadow follows the card and the cards waiting behind it. Return and Escape are the buttons' own shortcuts; `1`–`9` and `←` reach the question card through `FloatingPanel.sendEvent`, unless you're typing in "Other".
- **The welcome window runs only read-only commands by itself** (`claude --version`, `claude plugin list --json`). The two plugin commands run only from "Run them for me", which shows each command and its output; they get your login shell's PATH, an empty stdin and `GIT_TERMINAL_PROMPT=0`, so nothing can wait for input nobody sees. Its test request goes through the bundled bridge to Yaap's own socket, with no `CLAUDE_PID`, so it belongs to no session and nothing reaches Claude.
- **The panel sits in a corner** (`panelCorner`, top right by default), 16 pt from the edges of the visible frame, and grows away from it. A press anywhere that isn't a control lands on `DragHandle`, under the whole panel: `PanelController.press` tracks the drag itself (so it knows how fast you threw it), then `PanelPlacement.release` picks the corner, or a tuck into a side with no screen beyond it. Yaap remembers the corner and screen (`panelScreen`), not the tuck. A drag never gives the panel the keyboard; a click does.
- **Yaap moves the window itself** (`PanelMover`): appearing, fading, sliding, throwing and tucking all run on one timer on the main queue, never on the system's window animations. A height change mid-move only changes the height, which is what clipped the panel when a card arrived as it appeared. It also means motion finishes in the tests, where the system's window animations never do.
- **Holding ⌘** while the panel has focus shows each button's key after 0.3 s (`FloatingPanel` passes `flagsChanged` on). The panel has no focus outline.
- **Settings** (⌘, in the menu) holds the corner, the sound, "Show even in the app that asked" (`showInAskingApp`) and launch at login. Each change applies and saves at once.
- **The sound** (`sound`, off by default) plays when a card arrives and the panel shows for it: not while it waits for you to leave the app that asked, not for a card joining a queue already on screen, and at most once every 2 s.
- **Launch at login** is `SMAppService.mainApp`, off until you turn it on. If macOS wants approval, the menu and the window link to System Settings › Login Items.

## What it must do

The Phase 1 brief, kept for its rules. How the cards look and behave now is [the design direction](../design/README.md): three bands, questions one at a time, "Always allow" as a checkbox, the queue behind the front card.

1. **Menu-bar app, no Dock icon** (`LSUIElement`). The menu shows the number of waiting cards and has "Show panel", "Copy plugin install command" (`claude plugin install yaap@yaap --scope user`) and "Quit Yaap". (Phase 2 added "Welcome…" and "Launch at Login", and the copy item now copies both plugin commands.)
2. **Listen** on `~/Library/Application Support/Yaap/yaap.sock`:
   - The folder is `0700` and the socket `0600`.
   - Replace a stale socket. If another Yaap is already listening, show an alert and quit.
   - Check every peer's user ID with `getpeereid` and drop anyone else.
   - One JSON object per line, one connection per message. A request's connection stays open until you decide.
3. **Floating panel.** It must **never take focus** from the app you're typing in. Use an `NSPanel` with:
   - style `.nonactivatingPanel`, `isFloatingPanel = true`, `becomesKeyOnlyIfNeeded = true`, `hidesOnDeactivate = false`, level `.floating`
   - `collectionBehavior` `[.canJoinAllSpaces, .fullScreenAuxiliary]`

   Show it when there's a card and hide it when there's none. Put it top-right by default and remember where you drag it.
4. **Cards**, oldest first, with "+N waiting" for the rest. Each card shows the app (`host.app`), the project (the last part of `hook.cwd`) and the tool.
   - **Permission:**
     - What it shows: for `Bash`, the full command (monospace, scrollable, never cut short) plus Claude's description. For `Edit`, the file and old → new. For `Write`, the file. For `WebFetch`, the URL. Otherwise the tool name (with `mcp_server` for MCP tools) and its input as JSON. (Since Nov 29, every kind in design/README.md: notebook cells, reading outside the project, web searches and plans too, code highlighted by its file's type, and the session's title on the strip.)
     - Buttons: **Allow**, **Deny**, **Answer in Claude** (`pass`), and one button or menu item per "always allow" option. Get the options and their wording from [`protocol/vectors/always-allow.json`](../protocol/vectors/always-allow.json).
   - **Question:**
     - Each question with its options: radio buttons, or checkboxes when `multiSelect`. Add an "Other" text field.
     - **Send** is enabled once every question has an answer; multi-select answers are labels joined by `", "`. There's also **Answer in Claude**.
   - **No accidental clicks.** Buttons are disabled for 0.4 s after a card appears or moves to the front.
   - **Keyboard,** only while the panel is key (you clicked into it): Return = Allow or Send, Escape = Answer in Claude. No global hotkeys.
5. **Withdrawal:** port `settles` from [`bridge/src/cards.rs`](../bridge/src/cards.rs), and pass every case in [`protocol/vectors/settles.json`](../protocol/vectors/settles.json). When a card settles, reply `pass` and remove it. Also remove a card when its connection closes.
6. **Bundled bridge.**
   - A build phase builds `../bridge` with `cargo build --release` for `aarch64-apple-darwin` and `x86_64-apple-darwin`, joins them with `lipo`, and copies the result to `Contents/Helpers/yaap-bridge`.
   - On launch, the app links `~/Library/Application Support/Yaap/bin/yaap-bridge` to it, replacing a stale link. That's where the plugin's shim looks.
7. **Never:**
   - approve or answer without a click
   - open a network port
   - send anything off the Mac
   - log hook payloads by default

## Structure (suggested)

- **`YaapCore`**, a Swift package in `macos/YaapCore`, Foundation only:
  - message types and JSON (request, event, decision)
  - always-allow options and wording
  - `settles`

  Its tests run [`protocol/vectors/`](../protocol/vectors/) and [`protocol/fixtures/`](../protocol/fixtures/). It has no AppKit, so `swift test` works from the command line.
- **The `Yaap` app target:**
  - `SocketServer`: BSD sockets with `DispatchSource`, or one thread per connection
  - `CardStore` (`@MainActor`, `@Observable`)
  - `PanelController` (the `NSPanel`)
  - the SwiftUI card views, `BridgeInstaller` and the `MenuBarExtra`
- **Project file:** generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `macos/project.yml`, so it builds and tests from the command line:
  ```bash
  cd macos && xcodegen generate && xcodebuild -project Yaap.xcodeproj -scheme Yaap build
  ```
  Don't commit the generated `Yaap.xcodeproj`.
- Swift 6 language mode, macOS 14 deployment target, no third-party packages in Phase 1.
- Bundle ID `io.github.cesarvenzac.Yaap`. Never put "Claude" in it.

## Done when

1. ✅ `swift test` passes in `YaapCore`, covering every vector and fixture.
2. ✅ An integration test drives the app's `SocketServer` with the real `yaap-bridge`: allow, deny, always-allow, answer, pass, withdrawal on `Stop`, and removal when the bridge is killed.
3. ✅ These manual checks on your Mac pass (Nov 28, 2026), with the plugin installed (`claude plugin install yaap@yaap --scope user`). Write the results into `../PLAN.md`.
   1. Allow, Deny and Always allow from the panel, in the Desktop app and in the terminal. Claude's own prompt closes by itself.
   2. Answering a question from the panel in the Desktop app.
   3. Answering in Claude instead: the card disappears. Note **when**; this answers "what fires when you Deny in Claude".
   4. Two sessions asking at once: the cards queue.
   5. The panel never takes focus from the app you're typing in, including over a full-screen app.
   6. Quit Yaap: Claude asks as usual. Start it again: everything works.
   7. Questions in the terminal. Answered (Sprint 1, Nov 28): Claude waits for the `PreToolUse` question hook there and shows nothing meanwhile, so the terminal's questions now come from the `PermissionRequest` Claude sends while its question screen shows (protocol rule 6). Check: a question in the terminal shows in the panel and in Claude at once, and answering in either one closes the other.
   8. Questions in the Desktop app, answered there (Nov 29). The Desktop app now waits for the `PreToolUse` hook too (its Approve button kept loading), so its questions come from the `PermissionRequest` as well. Check: a question in the Desktop app shows in the panel and in Claude at once; answering in Claude moves on at once and the card goes away; answering in Yaap closes Claude's question. Passed on Nov 29 with the installed app.
   9. Claude Code in VS Code or Cursor (Nov 29, Cursor). Check: a command and a question show in the panel as "Answer in Cursor" (or VS Code); answering in either place works, and answering in the editor removes the card.
   10. A hook that times out (Nov 29, with the timeout cut to 20 s in a copy of the plugin). Check: the card leaves Yaap when the hook stops, and Claude's own prompt still works.
   11. VoiceOver and the keyboard (Nov 29). With a card showing, `swift scripts/ax-tree.swift` prints what VoiceOver reads: the card as one sentence ("Permission request from yaap on branch sprint-1, in iTerm: Bash command, …"), its title as a heading, checkboxes as checkboxes, and its buttons by name. Check by hand: VoiceOver announces a card as it shows; ⌃⌥Y gives the panel the keys from any app, and Return, Escape and the number keys answer; with Increase Contrast on, hairlines are darker.

## What you need on the Mac

- **Xcode**, plus its command line tools (`xcode-select --install`).
- **Rust**, for the bundled bridge:
  ```bash
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
  ```
  then:
  ```bash
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  ```
- **XcodeGen:**
  ```bash
  brew install xcodegen
  ```
