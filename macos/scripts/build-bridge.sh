#!/bin/bash
# build-bridge.sh: builds yaap-bridge for Apple silicon and Intel, joins the
# two with lipo, and puts the result in the app at Contents/Helpers/yaap-bridge.
#
# Xcode runs this as the Yaap target's last build phase. By hand:
#   macos/scripts/build-bridge.sh path/to/yaap-bridge
#
# Needs Rust with both targets (see macos/README.md):
#   rustup target add aarch64-apple-darwin x86_64-apple-darwin
# Runs on the stock macOS /bin/bash 3.2.

set -euo pipefail

export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

here="$(cd "$(dirname "$0")" && pwd)"
manifest="$here/../../bridge/Cargo.toml"
target_dir="$here/../../bridge/target"

if [ "$#" -ge 1 ]; then
  out="$1"
else
  out="${TARGET_BUILD_DIR:?}/${CONTENTS_FOLDER_PATH:?}/Helpers/yaap-bridge"
fi

if ! command -v cargo > /dev/null 2>&1; then
  echo "error: cargo not found. Install Rust to bundle yaap-bridge: see macos/README.md." >&2
  exit 1
fi

for target in aarch64-apple-darwin x86_64-apple-darwin; do
  if command -v rustup > /dev/null 2>&1 && ! rustup target list --installed | grep -qx "$target"; then
    echo "error: the Rust target $target is missing. Run: rustup target add $target" >&2
    exit 1
  fi
  # Xcode's own build settings would leak into rustc; give cargo a clean
  # environment apart from the deployment target.
  env -i HOME="$HOME" PATH="$PATH" TMPDIR="${TMPDIR:-/tmp}" \
    MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}" \
    cargo build --manifest-path "$manifest" --release --locked --quiet --bin yaap-bridge --target "$target"
done

mkdir -p "$(dirname "$out")"
lipo -create -output "$out.tmp" \
  "$target_dir/aarch64-apple-darwin/release/yaap-bridge" \
  "$target_dir/x86_64-apple-darwin/release/yaap-bridge"
chmod 755 "$out.tmp"
mv -f "$out.tmp" "$out"

# Sign it like the app (ad hoc when there's no identity), so the app's own
# signature can seal it.
if [ "${CODE_SIGNING_ALLOWED:-YES}" != "NO" ]; then
  codesign --force --options runtime --timestamp=none --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$out"
fi

echo "yaap-bridge: $(lipo -archs "$out") → $out"
