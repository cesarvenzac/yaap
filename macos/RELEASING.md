# Releasing Yaap for macOS

What users get: **`Yaap.dmg`**, signed with a Developer ID, notarized by Apple and stapled, attached to a GitHub release on the public repository. The site's Download button points at `releases/latest/download/Yaap.dmg`. A Homebrew cask and Sparkle updates follow (below).

Releases are built on the maintainer's Mac with [`scripts/release.sh`](scripts/release.sh), not in CI: GitHub Actions bills macOS minutes at 10x, and a release needs the Developer ID, which stays on the maintainer's Mac.

## Once: your Developer ID

Only the maintainer does this, on their own Mac. Credentials never go in the repository, a script, or a chat.

1. **The certificate.** Xcode → Settings → Accounts → your team → Manage Certificates → + → **Developer ID Application**. Check it's there:

   ```bash
   security find-identity -v -p codesigning
   ```

   The name to use looks like `Developer ID Application: Your Name (TEAMID)`.

2. **Notary credentials**, saved in your keychain under a name (here `yaap`). It asks for an app-specific password, which you make at [account.apple.com](https://account.apple.com) → Sign-In and Security → App-Specific Passwords:

   ```bash
   xcrun notarytool store-credentials yaap --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
   ```

## Once: your update key

Yaap updates itself with [Sparkle](https://sparkle-project.org) (design/README.md, "Updates"). Each release is signed with a private key that never leaves your keychain; the app carries the public half and installs nothing else. Until the public key is in [`project.yml`](project.yml), builds don't update themselves and never go online.

1. Build once (any build fetches Sparkle), then make the key pair. It goes into your login keychain and the command prints the public key:

   ```bash
   macos/build.noindex/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys
   ```

2. Put the printed public key in `SPARKLE_PUBLIC_KEY` in [`project.yml`](project.yml) and commit it. It isn't secret.
3. Keep a copy of the private key somewhere safe and offline. Without it, no update can ever reach the people who installed Yaap:

   ```bash
   macos/build.noindex/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys -x yaap-update-key.txt
   ```

## Each release

1. Bump the version: `CFBundleShortVersionString` and `CFBundleVersion` in [`project.yml`](project.yml), and `version` in [`../bridge/Cargo.toml`](../bridge/Cargo.toml). `CFBundleVersion` is what Sparkle compares, so it must go up with every release (0.9.0 is build 2).
2. Write the release notes in `notes/<version>.md`: a few plain lines for people who use Yaap. Sparkle shows them in its update window, and the GitHub release uses the same file.
3. Run the tests listed in [`../CLAUDE.md`](../CLAUDE.md).
4. Build, sign, notarize and pack (a few minutes; it waits for Apple):

   ```bash
   YAAP_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" YAAP_NOTARY_PROFILE=yaap macos/scripts/release.sh
   ```

   It writes `macos/dist/Yaap.dmg`, `Yaap-<version>.dmg` and `SHA256SUMS`, and ends with Gatekeeper's verdict (`accepted`, `source=Notarized Developer ID`). It signs Sparkle's helpers inside out before the app. With the update key in the build, it also writes `appcast.xml`, the update feed, signed with your private key (your keychain may ask once).
5. Try it as a user would: another Mac or a new user account, open the DMG, drag Yaap to Applications, open it, install the plugin, and approve one request.
6. Publish (public repository only, and only when you mean to):

   ```bash
   gh release create v0.9.0 macos/dist/Yaap.dmg macos/dist/Yaap-0.9.0.dmg macos/dist/appcast.xml --title "Yaap 0.9.0" --notes-file macos/notes/0.9.0.md
   ```

   All three files: the site links to `Yaap.dmg`, and the feed points at `Yaap-<version>.dmg`. The app reads the feed at `releases/latest/download/appcast.xml`, so the newest release must be GitHub's "latest": don't mark it a pre-release, even during the beta.

7. Homebrew: set `version` and `sha256` (from `SHA256SUMS`) in [`packaging/yaap.rb`](packaging/yaap.rb) and push it to the tap (below).

## Before there's a Developer ID

`macos/scripts/release.sh` with no variables makes an **ad hoc signed** DMG. It's fine for testers you know, not for the site: on macOS 15 and later the first open is blocked, and they allow it in System Settings → Privacy & Security → **Open Anyway**.

## Homebrew

[`packaging/yaap.rb`](packaging/yaap.rb) is the cask. Start with a tap of your own, a public repository named `homebrew-yaap` with the file at `Casks/yaap.rb`:

```bash
brew install --cask cesarvenzac/yaap/yaap
```

The official `homebrew/cask` comes later: it wants a project people already use (stars, downloads), a notarized DMG and a stable download URL.
