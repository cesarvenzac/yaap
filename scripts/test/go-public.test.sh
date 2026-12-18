#!/bin/bash
# Tests for scripts/go-public.sh, on small made-up repositories. Runs on macOS
# (/bin/bash 3.2) and Linux.
#   bash scripts/test/go-public.test.sh
#
# The things it plants (a home folder, an ID, an email, a key) are put
# together as the test runs, so this file passes the script's own checks.

set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
KIT="$ROOT/scripts/go-public.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/yaap-go-public-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

failed=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; [ -n "${2:-}" ] && printf '     %s\n' "$2"; failed=$((failed + 1)); }

n=0
# A new source repository with one clean commit, in $src.
fresh() {
  n=$((n + 1))
  src="$WORK/src$n"
  mkdir -p "$src"
  git -C "$src" init -q -b main
  git -C "$src" config user.name "Test Maintainer"
  git -C "$src" config user.email "you@example.com"
  printf 'cwd /Users/you/demo, session 11111111-2222-4333-8444-555555555555\n' > "$src/notes.txt"
  commit "$src"
}
commit() { git -C "$1" add -A -f && git -C "$1" -c commit.gpgsign=false commit -q -m change; }
kit() { # SRC OUT [OPTIONS...]
  bash "$KIT" --repo "$1" --ref HEAD --no-tests --out "$2" "${@:3}"
}
u="/Users/"

# 1. A clean tree: one commit, by the repo's git user, holding exactly what's
#    committed (not untracked files, not uncommitted changes).
fresh
mkdir -p "$src/.claude" && echo '{}' > "$src/.claude/settings.local.json"
echo "not committed" >> "$src/notes.txt"
out="$(kit "$src" "$WORK/out1" 2>&1)"; status=$?
if [ "$status" = 0 ]; then pass "a clean tree is made"; else fail "a clean tree is made" "status=$status $out"; fi
count="$(git -C "$WORK/out1" rev-list --count HEAD 2> /dev/null)"
if [ "$count" = 1 ]; then pass "one commit"; else fail "one commit" "count=$count"; fi
author="$(git -C "$WORK/out1" log -1 --format='%an <%ae> / %cn <%ce>')"
if [ "$author" = "Test Maintainer <you@example.com> / Test Maintainer <you@example.com>" ]; then pass "by the repo's git user"; else fail "by the repo's git user" "$author"; fi
files="$(git -C "$WORK/out1" ls-files | tr '\n' ' ')"
if [ "$files" = "notes.txt " ]; then pass "untracked files stay behind"; else fail "untracked files stay behind" "$files"; fi
if ! grep -q "not committed" "$WORK/out1/notes.txt"; then pass "uncommitted changes stay behind"; else fail "uncommitted changes stay behind"; fi
case "$out" in *"Nothing is published"*"gh repo create cesarvenzac/yaap --public"*) pass "ends with the publish commands" ;; *) fail "ends with the publish commands" "$out" ;; esac

# 2. --name and --email choose who the commit is by.
kit "$src" "$WORK/out2" --name "Someone Else" --email "123+else@users.noreply.github.com" > /dev/null 2>&1
author="$(git -C "$WORK/out2" log -1 --format='%an <%ae>')"
if [ "$author" = "Someone Else <123+else@users.noreply.github.com>" ]; then pass "--name and --email"; else fail "--name and --email" "$author"; fi

# 3. A folder that's already there is left alone.
mkdir -p "$WORK/out3" && echo keep > "$WORK/out3/mine.txt"
kit "$src" "$WORK/out3" > /dev/null 2>&1; status=$?
if [ "$status" = 2 ] && [ "$(cat "$WORK/out3/mine.txt")" = keep ]; then pass "an existing folder is left alone"; else fail "an existing folder is left alone" "status=$status"; fi

# 4. A tracked file a .gitignore rule matches still goes.
fresh
printf 'build/\n' > "$src/.gitignore" && mkdir -p "$src/build" && echo kept > "$src/build/kept.txt"
commit "$src"
kit "$src" "$WORK/out4" > /dev/null 2>&1
if git -C "$WORK/out4" ls-files --error-unmatch build/kept.txt > /dev/null 2>&1; then pass "ignored but tracked files go too"; else fail "ignored but tracked files go too"; fi

# 5. Each kind of problem stops it: nothing is made, and the file is named.
refuses() { # LABEL FILE (the file is already planted in $src)
  out="$(kit "$src" "$WORK/bad$n" 2>&1)"; status=$?
  if [ "$status" = 1 ] && [ ! -e "$WORK/bad$n" ] && printf '%s' "$out" | grep -q "$2"; then
    pass "refuses $1"
  else
    fail "refuses $1" "status=$status $(printf '%s' "$out" | tail -3 | tr '\n' ' ')"
  fi
}
fresh; printf 'see %salice/Projects/app\n' "$u" > "$src/doc.md"; commit "$src"
refuses "a real home folder" "doc.md:1"
fresh; printf '{"session_id": "%s-%s"}\n' 3f2a9c1e 7b4d-4e8f-9a0b-1c2d3e4f5a6b > "$src/fixture.json"; commit "$src"
refuses "a real ID" "fixture.json:1"
fresh; printf 'mail %s@%s\n' alice mail-provider.fr > "$src/contact.txt"; commit "$src"
refuses "an email address" "contact.txt:1"
fresh; printf '%s OPENSSH PRIVATE KEY-----\nabc\n' "-----BEGIN" > "$src/id"; commit "$src"
refuses "a private key" "id:1"
case "$out" in *"PRIVATE KEY"*) fail "doesn't print the key" ;; *) pass "doesn't print the key" ;; esac
fresh; : > "$src/cert.p12"; commit "$src"
refuses "a certificate file" "cert.p12"
fresh; printf '\x89PNG\r\n\x1a\n\0\0\0tEXtFile\0%salice/render.blend\0' "$u" > "$src/render.png"; commit "$src"
refuses "a home folder in an image's metadata" "render.png"

# 6. The real repository passes its own checks (what's committed at HEAD).
out="$(bash "$KIT" --repo "$ROOT" --ref HEAD --no-tests --out "$WORK/real" --name "Test" --email "you@example.com" 2>&1)"; status=$?
if [ "$status" = 0 ]; then pass "this repository passes"; else fail "this repository passes" "$(printf '%s' "$out" | grep -E '✗|      ' | head -8 | tr '\n' ' ')"; fi

echo
if [ "$failed" -eq 0 ]; then echo "all passed"; else echo "$failed failed"; fi
[ "$failed" -eq 0 ]
