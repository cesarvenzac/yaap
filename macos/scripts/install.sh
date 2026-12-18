#!/bin/bash
# install.sh: builds Yaap in Release and installs it as /Applications/Yaap.app,
# the copy you use every day. It quits the running Yaap first and starts the
# new one, which re-links the bridge for the plugin.
#
#   macos/scripts/install.sh
#
# Builds go to macos/build.noindex/. Spotlight skips folders named *.noindex,
# so build copies don't show up as extra Yaap apps. Runs on /bin/bash 3.2.

set -euo pipefail

cd "$(dirname "$0")/.."
build=build.noindex/release
app="$build/Build/Products/Release/Yaap.app"

xcodegen generate --quiet
xcodebuild -project Yaap.xcodeproj -scheme Yaap -configuration Release -destination "generic/platform=macOS" -derivedDataPath "$build" -quiet build
codesign --verify --deep --strict "$app"

osascript -e 'quit app id "io.github.cesarvenzac.Yaap"' 2> /dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do
  pgrep -qf "/Yaap.app/Contents/MacOS/Yaap" || break
  sleep 0.5
done

# Replace, don't merge: files a new version dropped must go too.
rm -rf /Applications/Yaap.app
ditto "$app" /Applications/Yaap.app
open /Applications/Yaap.app
echo "Installed Yaap $(plutil -extract CFBundleShortVersionString raw /Applications/Yaap.app/Contents/Info.plist) in /Applications."
