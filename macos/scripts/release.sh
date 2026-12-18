#!/bin/bash
# release.sh: builds Yaap in Release and packs it as a DMG in macos/dist/.
#
#   macos/scripts/release.sh
#       Ad hoc signed: for trying the DMG, or for testers who'll open it with
#       System Settings > Privacy & Security > Open Anyway.
#
#   YAAP_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   YAAP_NOTARY_PROFILE=yaap macos/scripts/release.sh
#       Signed with your Developer ID, notarized by Apple and stapled: what
#       users download. YAAP_NOTARY_PROFILE names credentials you saved once
#       with `xcrun notarytool store-credentials` (see macos/RELEASING.md);
#       they stay in your keychain.
#
# Writes macos/dist/Yaap.dmg (the name the site links to), a copy named with
# the version, and their SHA-256. With the update key in the build
# (SPARKLE_PUBLIC_KEY in project.yml) and its private half in your keychain,
# also the update feed, macos/dist/appcast.xml, signed (macos/RELEASING.md). Builds go to macos/build.noindex/, which
# Spotlight skips. Runs on the stock macOS /bin/bash 3.2.

set -euo pipefail

cd "$(dirname "$0")/.."
build=build.noindex/release
app="$build/Build/Products/Release/Yaap.app"
dist=dist
identity="${YAAP_SIGN_IDENTITY:-}"
profile="${YAAP_NOTARY_PROFILE:-}"

if [ -n "$profile" ] && [ -z "$identity" ]; then
  echo "error: notarizing needs a Developer ID: set YAAP_SIGN_IDENTITY too." >&2
  exit 1
fi

step() { printf '\n==> %s\n' "$*"; }

step "Building Yaap (Release)"
xcodegen generate --quiet
xcodebuild -project Yaap.xcodeproj -scheme Yaap -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath "$build" -quiet build
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
build_number="$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"
echo "Yaap $version ($build_number)"

sign() {
  codesign --force --options runtime --timestamp --sign "$identity" "$@"
}

if [ -n "$identity" ]; then
  step "Signing with $identity"
  # Inside out: Sparkle's helpers and the bridge first, then the app that
  # seals them. Sparkle's XPC services keep their entitlements.
  sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
  for xpc in "$sparkle/XPCServices/Installer.xpc" "$sparkle/XPCServices/Downloader.xpc"; do
    if [ -e "$xpc" ]; then sign --preserve-metadata=entitlements "$xpc"; fi
  done
  sign "$sparkle/Autoupdate"
  sign "$sparkle/Updater.app"
  sign "$app/Contents/Frameworks/Sparkle.framework"
  sign "$app/Contents/Helpers/yaap-bridge"
  sign "$app"
fi
codesign --verify --deep --strict "$app"

notarize() {
  # $1: a .zip or .dmg to send to Apple; waits for the verdict.
  xcrun notarytool submit "$1" --keychain-profile "$profile" --wait
}

if [ -n "$profile" ]; then
  step "Notarizing the app"
  zip="$(mktemp -d)/Yaap.zip"
  ditto -c -k --keepParent "$app" "$zip"
  notarize "$zip"
  # Stapled, the app opens even offline on first launch.
  xcrun stapler staple "$app"
fi

step "Making the DMG"
mkdir -p "$dist"
stage="$(mktemp -d)"
ditto "$app" "$stage/Yaap.app"
ln -s /Applications "$stage/Applications"
dmg="$dist/Yaap.dmg"
rm -f "$dmg"
hdiutil create -quiet -volname "Yaap" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg"
rm -rf "$stage"

if [ -n "$identity" ]; then
  codesign --force --timestamp --sign "$identity" "$dmg"
fi
if [ -n "$profile" ]; then
  step "Notarizing the DMG"
  notarize "$dmg"
  xcrun stapler staple "$dmg"
  step "Checking what Gatekeeper will say"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
fi

cp -f "$dmg" "$dist/Yaap-$version.dmg"
(cd "$dist" && shasum -a 256 Yaap.dmg "Yaap-$version.dmg" > SHA256SUMS)

# The update feed: what Sparkle in earlier versions reads to find this one
# (design/README.md, "Updates"). generate_appcast signs the DMG with the
# private key in your keychain; a build without the public key gets no feed.
key="$(plutil -extract SUPublicEDKey raw "$app/Contents/Info.plist" 2>/dev/null || true)"
rm -f "$dist/appcast.xml"
if [ -n "$key" ]; then
  step "Writing the update feed"
  tools="$build/SourcePackages/artifacts/sparkle/Sparkle/bin"
  feed="$(mktemp -d)"
  cp "$dist/Yaap-$version.dmg" "$feed/"
  # The release notes, macos/notes/<version>.md, go in the feed: Sparkle's
  # update window shows them.
  notes="notes/$version.md"
  if [ -f "$notes" ]; then cp "$notes" "$feed/Yaap-$version.md"; fi
  "$tools/generate_appcast" --embed-release-notes --download-url-prefix "https://github.com/cesarvenzac/yaap/releases/download/v$version/" "$feed"
  cp "$feed/appcast.xml" "$dist/appcast.xml"
  rm -rf "$feed"
  # Sparkle installs nothing unsigned: a feed without a signature would strand
  # everyone on this version. It happens when the keychain's key isn't the
  # one in the build.
  if ! grep -q 'sparkle:edSignature=' "$dist/appcast.xml"; then
    echo "error: the update feed isn't signed. Is the private key in your keychain the one whose public half is in project.yml?" >&2
    exit 1
  fi
fi

step "Done"
if [ -n "$profile" ]; then
  echo "Signed and notarized: $dist/Yaap.dmg (Yaap $version)"
elif [ -n "$identity" ]; then
  echo "Signed but not notarized: Gatekeeper will still warn. $dist/Yaap.dmg (Yaap $version)"
else
  echo "Ad hoc signed, for testing: $dist/Yaap.dmg (Yaap $version)"
fi
cat "$dist/SHA256SUMS"
if [ -f "$dist/appcast.xml" ]; then
  echo "Update feed: $dist/appcast.xml (upload it with the DMGs)"
else
  echo "No update feed: this build has no update key (SPARKLE_PUBLIC_KEY in project.yml)."
fi
