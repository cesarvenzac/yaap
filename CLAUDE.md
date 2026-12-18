# Yaap

Yaap is a floating panel that approves Claude Code permission requests and answers its questions. It ships for macOS first, then Windows. Read [PLAN.md](PLAN.md) for the goals, decisions and phases, and [spike/README.md](spike/README.md) for the current phase.

## Layout

- `bridge/`: Rust crate with `yaap-bridge` (run by the hooks) and `yaap-dev-app` (terminal stand-in for the app). `src/protocol.rs` and `src/cards.rs` are the reference the native apps follow
- `plugin/`: the `yaap` Claude Code plugin (`hooks/hooks.json`, `scripts/yaap-hook` shim)
- `spike/`: Phase 0 test kit (the `yaap-spike` plugin, `report.py`, tests) and results
- `protocol/`: bridge ↔ app messages; `protocol/vectors/` holds test cases every implementation must pass; `protocol/fixtures/` holds recorded hook payloads
- `macos/`: the app (SwiftUI + AppKit). `YaapCore/` is its protocol code as a Swift package; `project.yml` generates the Xcode project with XcodeGen (don't commit `Yaap.xcodeproj`)
- `brand/`: the ツ mark, colours, icon renders, and the tools that made them (see its README)
- `design/`: the design direction for the panel and its motion, with exact values. The site's hero panel is its working prototype; the app follows both
- `scripts/go-public.sh`: makes the fresh public repository and checks it (PLAN.md, Going public)
- `cloudflare.config.ts`, `package.json`: the site on Cloudflare, deployed with the pinned `cf` CLI (`npm run site:deploy`; site/README.md, Publishing)
- `windows/` (WinUI 3), `site/`, `docs/` (images for the README: the card screenshots come from the snapshot tests, `TEST_RUNNER_YAAP_SNAPSHOTS`)
- `.claude-plugin/marketplace.json`: this repo as a plugin marketplace

## Rules

- The product name is Yaap. Never put "Claude", "Claude Code" or "Anthropic" in a product name, bundle ID, icon or logo. Saying "works with Claude Code" in copy is fine.
- No code path may approve a request or answer a question without an explicit user action.
- Hook code exits 0 and prints nothing whenever it can't decide. Claude Code then shows its own prompt. Stdout carries only valid hook JSON.
- Scrub fixtures of real paths, commands, file contents and IDs before committing them.
- Commits and pull requests carry no Claude attribution: no `Co-Authored-By` trailer and no "Generated with Claude Code" line. Commit as the repo's git user. The repo goes public when the beta starts (Dec 14, 2026) as a fresh, squashed repository: see PLAN.md, Going public.
- Shell scripts run on the stock macOS `/bin/bash` 3.2, so no associative arrays and no `${var,,}`. Python scripts run on 3.9 with the standard library only.
- The native apps follow `protocol/README.md` exactly. A behaviour change goes into `bridge/src/protocol.rs` or `cards.rs` and its tests first, then into the apps.
- Tests: `cd bridge && cargo test` (and `cargo clippy --all-targets -- -D warnings`), `bash plugin/test/yaap-hook.test.sh`, `bash scripts/test/go-public.test.sh`, `node spike/test/popup.test.js`, `bash spike/test/hook.test.sh`, `python3 site/check.py`, `npm ci && npm run site:check` (the site's deploy, dry run), `cd macos/YaapCore && swift test`, and `cd macos && xcodegen generate && xcodebuild -project Yaap.xcodeproj -scheme Yaap -derivedDataPath build.noindex/DerivedData test` (build into `macos/build.noindex/`, which Spotlight skips, so build copies don't show up as extra Yaap apps). Check plugins with `claude plugin validate <folder>`. CI runs the Linux ones on every push (`ci.yml`), and the Mac-only ones (the app, and the shell scripts under `/bin/bash` 3.2) on pull requests that touch them (`macos.yml`): macOS minutes count 10x on a private repo, so run the tests locally first.
