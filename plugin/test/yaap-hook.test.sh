#!/bin/bash
# Tests for plugin/scripts/yaap-hook. Runs on macOS and Linux.
#   bash plugin/test/yaap-hook.test.sh

set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SHIM="$ROOT/plugin/scripts/yaap-hook"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/yaap-shim-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

failed=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; [ -n "${2:-}" ] && printf '     %s\n' "$2"; failed=$((failed + 1)); }

# A stand-in bridge that shows what it was given.
cat > "$WORK/fake-bridge" <<'FAKE'
#!/bin/sh
printf 'args=%s stdin=%s\n' "$*" "$(cat)"
FAKE
chmod +x "$WORK/fake-bridge"

run() { # HOME YAAP_BRIDGE ARGS... (stdin: {"x":1})
  local home="$1" bridge="$2"; shift 2
  printf '{"x":1}' | env -u YAAP_BRIDGE HOME="$home" ${bridge:+YAAP_BRIDGE="$bridge"} "$SHIM" "$@"
}

# 1. No app installed: no output, exit 0.
mkdir -p "$WORK/empty-home"
out="$(run "$WORK/empty-home" "" permission)"; status=$?
if [ "$status" = 0 ] && [ -z "$out" ]; then pass "no bridge: exit 0, no output"; else fail "no bridge: exit 0, no output" "status=$status out=$out"; fi

# 2. YAAP_BRIDGE wins and gets the arguments and stdin.
out="$(run "$WORK/empty-home" "$WORK/fake-bridge" event)"
if [ "$out" = 'args=event stdin={"x":1}' ]; then pass "YAAP_BRIDGE gets args and stdin"; else fail "YAAP_BRIDGE gets args and stdin" "$out"; fi

# 3. The app's link in Application Support (a path with a space) is found.
home="$WORK/home with space"
mkdir -p "$home/Library/Application Support/Yaap/bin"
ln -s "$WORK/fake-bridge" "$home/Library/Application Support/Yaap/bin/yaap-bridge"
out="$(run "$home" "" permission)"
if [ "$out" = 'args=permission stdin={"x":1}' ]; then pass "finds ~/Library/Application Support/Yaap/bin/yaap-bridge"; else fail "finds the Application Support link" "$out"; fi

# 4. A YAAP_BRIDGE that isn't executable is skipped.
touch "$WORK/not-executable"
out="$(run "$WORK/empty-home" "$WORK/not-executable" permission)"
if [ -z "$out" ]; then pass "non-executable YAAP_BRIDGE is skipped"; else fail "non-executable YAAP_BRIDGE is skipped" "$out"; fi

# 5. A broken link (app removed) behaves like no app.
home2="$WORK/home2"
mkdir -p "$home2/Library/Application Support/Yaap/bin"
ln -s "$WORK/gone" "$home2/Library/Application Support/Yaap/bin/yaap-bridge"
out="$(run "$home2" "" permission)"; status=$?
if [ "$status" = 0 ] && [ -z "$out" ]; then pass "broken link: exit 0, no output"; else fail "broken link: exit 0, no output" "$out"; fi

# 6. With the real bridge and no app running: still nothing.
real="$ROOT/bridge/target/debug/yaap-bridge"
if [ -x "$real" ]; then
  out="$(printf '{"session_id":"s"}' | env HOME="$WORK/empty-home" YAAP_BRIDGE="$real" YAAP_SOCKET="$WORK/none.sock" "$SHIM" permission)"; status=$?
  if [ "$status" = 0 ] && [ -z "$out" ]; then pass "real bridge, no app: exit 0, no output"; else fail "real bridge, no app" "$out"; fi
else
  echo "skip real bridge test (build bridge/ first)"
fi

# 7. No plugin in this marketplace keeps a bin/ folder. Claude Code puts its
#    files on the Bash tool's PATH, so Claude could run the shim as a bare
#    command, and since 2.1.336 `claude plugin validate` warns about it.
for dir in plugin spike/plugin; do
  if [ -e "$ROOT/$dir/bin" ]; then
    fail "$dir has no bin/ folder" "move its files to $dir/scripts/ and run them by path"
  else
    pass "$dir has no bin/ folder"
  fi
done

echo
if [ "$failed" -eq 0 ]; then echo "all passed"; else echo "$failed failed"; fi
[ "$failed" -eq 0 ]
