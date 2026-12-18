#!/bin/bash
# Tests for spike/plugin/scripts/yaap-spike and spike/tools/report.py.
# Runs on Linux and macOS; popup mode uses a fake osascript.
#   bash spike/test/hook.test.sh

set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT/spike/plugin/scripts/yaap-spike"
REPORT="$ROOT/spike/tools/report.py"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/yaap-hook-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
export YAAP_SPIKE_DIR="$WORK/state"

failed=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; [ -n "${2:-}" ] && printf '     %s\n' "$2"; failed=$((failed + 1)); }

permission='{"session_id":"s1","cwd":"/tmp/demo","hook_event_name":"PermissionRequest","tool_name":"Bash",
  "tool_input":{"command":"echo \"hi\"\nsecond line"},"permission_suggestions":[{"type":"addRules","rules":[{"toolName":"Bash","ruleContent":"echo hi"}],"behavior":"allow","destination":"session"}]}'

valid_jsonl() { python3 -c 'import json,sys; [json.loads(l) for l in open(sys.argv[1]) if l.strip()]' "$1" 2>&1; }
last_field() { python3 -c 'import json,sys; print(json.loads(open(sys.argv[1]).read().splitlines()[-1]).get(sys.argv[2], ""))' "$YAAP_SPIKE_DIR/events.jsonl" "$1"; }

# 1. log role: records start and end, prints nothing.
out="$(printf '%s' "$permission" | "$HOOK" log)"
if [ -z "$out" ] && [ "$(wc -l < "$YAAP_SPIKE_DIR/events.jsonl" | tr -d ' ')" = 2 ]; then pass "log records two lines and prints nothing"
else fail "log records two lines and prints nothing" "stdout: $out"; fi
err="$(valid_jsonl "$YAAP_SPIKE_DIR/events.jsonl")"
if [ -z "$err" ]; then pass "log lines are valid JSON (payload with newlines and quotes)"; else fail "log lines are valid JSON" "$err"; fi

# 2. permission role without a mode file behaves like log.
out="$(printf '%s' "$permission" | "$HOOK" permission)"
if [ -z "$out" ] && [ "$(last_field result)" = "recorded" ]; then pass "no mode file: permission only records"; else fail "no mode file: permission only records" "$out"; fi

# 3. hold mode waits and gives no decision.
echo "hold 1" > "$YAAP_SPIKE_DIR/mode"
out="$(printf '%s' "$permission" | "$HOOK" permission)"
if [ -z "$out" ] && [ "$(last_field result)" = "held 1s, no decision" ]; then pass "hold 1 waits and gives no decision"; else fail "hold 1 waits and gives no decision" "$(last_field result)"; fi

# 4. hold mode records being cancelled by SIGTERM, quickly.
echo "hold 30" > "$YAAP_SPIKE_DIR/mode"
printf '%s' "$permission" | "$HOOK" permission > "$WORK/out4" &
pid=$!
sleep 1
kill -TERM "$pid"
begin=$(date +%s)
wait "$pid"
took=$(( $(date +%s) - begin ))
if [ "$(last_field result)" = "killed:TERM" ] && [ "$took" -le 2 ] && [ ! -s "$WORK/out4" ]; then pass "hold records killed:TERM and stops at once"
else fail "hold records killed:TERM and stops at once" "result=$(last_field result) took=${took}s"; fi

# 5. popup mode prints the dialog's decision (fake osascript).
cat > "$WORK/fake-osascript" <<'EOF'
#!/bin/bash
# args: -l JavaScript popup.js ROLE PAYLOAD_FILE
[ -f "$5" ] || exit 3
echo '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}'
EOF
chmod +x "$WORK/fake-osascript"
echo popup > "$YAAP_SPIKE_DIR/mode"
out="$(printf '%s' "$permission" | YAAP_SPIKE_OSASCRIPT="$WORK/fake-osascript" "$HOOK" permission)"
if [ "$out" = '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}' ] && [ "$(last_field result)" = "decision" ]
then pass "popup prints the decision and logs it"; else fail "popup prints the decision and logs it" "$out"; fi

# 6. popup mode: a dialog that prints nothing means no decision.
printf '#!/bin/bash\nexit 0\n' > "$WORK/silent-osascript"; chmod +x "$WORK/silent-osascript"
out="$(printf '%s' "$permission" | YAAP_SPIKE_OSASCRIPT="$WORK/silent-osascript" "$HOOK" permission)"
if [ -z "$out" ]; then pass "popup with no answer prints nothing"; else fail "popup with no answer prints nothing" "$out"; fi

# 7. popup mode: cancelling the hook closes the dialog.
printf '#!/bin/bash\nsleep 30\n' > "$WORK/slow-osascript"; chmod +x "$WORK/slow-osascript"
printf '%s' "$permission" | YAAP_SPIKE_OSASCRIPT="$WORK/slow-osascript" "$HOOK" permission > /dev/null &
pid=$!
sleep 1
kill -TERM "$pid"; wait "$pid"
sleep 0.2
if [ "$(last_field result)" = "killed:TERM while dialog open" ] && ! pgrep -f "$WORK/slow-osascript" > /dev/null
then pass "cancelling the hook closes the dialog"; else fail "cancelling the hook closes the dialog" "$(last_field result)"; pkill -f "$WORK/slow-osascript"; fi

# 8. popup mode off macOS without a stand-in does nothing.
if [ "$(uname)" != "Darwin" ]; then
  out="$(printf '%s' "$permission" | "$HOOK" permission)"
  if [ -z "$out" ] && [ "$(last_field result)" = "popup mode needs macOS" ]; then pass "popup off macOS does nothing"; else fail "popup off macOS does nothing" "$out"; fi
fi

# 9. empty input and an unwritable log folder still exit 0 silently.
out="$(printf '' | "$HOOK" permission)"; status=$?
if [ "$status" = 0 ] && [ -z "$out" ]; then pass "empty input: exit 0, no output"; else fail "empty input: exit 0, no output" "status=$status"; fi
out="$(printf '%s' "$permission" | YAAP_SPIKE_DIR=/proc/nope "$HOOK" permission 2>/dev/null)"; status=$?
if [ "$status" = 0 ] && [ -z "$out" ]; then pass "unwritable log folder: exit 0, no output"; else fail "unwritable log folder: exit 0, no output" "status=$status"; fi

# 10. report.py reads the log.
table="$(python3 "$REPORT")"
if printf '%s' "$table" | grep -q "PermissionRequest" && printf '%s' "$table" | grep -q "decided: allow" && printf '%s' "$table" | grep -q "killed:TERM"
then pass "report shows events, decisions and cancellations"; else fail "report shows events, decisions and cancellations" "$table"; fi
sugg="$(python3 "$REPORT" --suggestions)"
if printf '%s' "$sugg" | grep -q '"ruleContent": "echo hi"'; then pass "report --suggestions lists suggestions"; else fail "report --suggestions lists suggestions" "$sugg"; fi
python3 "$REPORT" --fixtures "$WORK/fixtures" > /dev/null
count="$(ls "$WORK/fixtures" | wc -l | tr -d ' ')"
if [ "$count" = 3 ] && [ -f "$WORK/fixtures/PermissionRequest-Bash-3.json" ]; then pass "report --fixtures writes one file per kind (capped at 3)"; else fail "report --fixtures" "$(ls "$WORK/fixtures")"; fi

# 11. host clues: listed values are kept, Claude-related values never are.
rm -f "$YAAP_SPIKE_DIR/events.jsonl"; echo log > "$YAAP_SPIKE_DIR/mode"
printf '%s' "$permission" | env __CFBundleIdentifier=com.example.host TERM_PROGRAM=Example.app \
  CLAUDE_CODE_OAUTH_TOKEN=sk-secret-value-123 ANTHROPIC_API_KEY=sk-ant-secret-456 CLAUDE_CODE_ENTRYPOINT=cli "$HOOK" permission > /dev/null
log="$(cat "$YAAP_SPIKE_DIR/events.jsonl")"
if printf '%s' "$log" | grep -q '"__CFBundleIdentifier":"com.example.host"' && printf '%s' "$log" | grep -q '"CLAUDE_CODE_ENTRYPOINT":"cli"' \
   && printf '%s' "$log" | grep -q '"CLAUDE_CODE_OAUTH_TOKEN"' && printf '%s' "$log" | grep -q '"ANTHROPIC_API_KEY"'
then pass "env: listed values and Claude-related names recorded"; else fail "env: listed values and Claude-related names recorded" "$log"; fi
if printf '%s' "$log" | grep -q 'secret'; then fail "env: secret values never logged" "$log"; else pass "env: secret values never logged"; fi
err="$(valid_jsonl "$YAAP_SPIKE_DIR/events.jsonl")"
if [ -z "$err" ]; then pass "env: log lines still valid JSON"; else fail "env: log lines still valid JSON" "$err"; fi
# The hook recorded its real parents, and run from a Mac app (a terminal, the
# Claude app) the outermost one names the host. The checks below are about a
# hook with no .app parent, so they read the log without its parents.
python3 -c 'import json, sys
rows = [json.loads(line) for line in open(sys.argv[1])]
for row in rows: row.pop("ancestors", None)
open(sys.argv[1], "w").write("".join(json.dumps(row) + "\n" for row in rows))' "$YAAP_SPIKE_DIR/events.jsonl"
hosts="$(python3 "$REPORT" --hosts)"
if printf '%s' "$hosts" | grep -q "== Example " && printf '%s' "$hosts" | grep -q "env __CFBundleIdentifier = com.example.host" \
   && printf '%s' "$hosts" | grep -q "env names: .*CLAUDE_CODE_OAUTH_TOKEN"
then pass "report --hosts shows each app's clues"; else fail "report --hosts shows each app's clues" "$hosts"; fi
table="$(python3 "$REPORT")"
if printf '%s' "$table" | grep -q "Example  "; then pass "report uses TERM_PROGRAM when no .app parent"; else fail "report uses TERM_PROGRAM when no .app parent" "$table"; fi

# 12. host naming from recorded parent chains (as seen on a real Mac).
cat > "$WORK/hosts.jsonl" <<'EOF'
{"t":"2026-11-28T15:30:12Z","epoch":1,"pid":11,"role":"log","mode":"log","phase":"start","ancestors":[{"pid":5,"comm":"/Users/you/Library/Application Support/Claude/claude-code/2.1.331/abc/claude.app/Contents/MacOS/claude"},{"pid":4,"comm":"/Applications/Claude.app/Contents/Helpers/disclaimer"},{"pid":3,"comm":"/Applications/Claude.app/Contents/MacOS/Claude"}],"payload":{"hook_event_name":"SessionStart","source":"startup"}}
{"t":"2026-11-28T15:30:13Z","epoch":2,"pid":12,"role":"log","mode":"log","phase":"start","ancestors":[{"pid":8,"comm":"claude"},{"pid":7,"comm":"-zsh"},{"pid":6,"comm":"/usr/bin/login"},{"pid":2,"comm":"/Applications/iTerm.app/Contents/MacOS/iTerm2"}],"payload":{"hook_event_name":"SessionStart","source":"startup"}}
{"t":"2026-11-28T15:30:14Z","epoch":3,"pid":13,"role":"log","mode":"log","phase":"start","ancestors":[{"pid":8,"comm":"claude"},{"pid":7,"comm":"-zsh"}],"env":{"__CFBundleIdentifier":"com.googlecode.iterm2","TERM_PROGRAM":"iTerm.app","names":[]},"payload":{"hook_event_name":"SessionStart","source":"startup"}}
EOF
apps="$(python3 "$REPORT" --log "$WORK/hosts.jsonl" | awk 'NR>2 {print $2}' | tr '\n' ' ')"
if [ "$apps" = "Claude iTerm iTerm " ]; then pass "host is the outermost app (Desktop's nested claude.app ignored)"; else fail "host is the outermost app" "got: $apps"; fi

echo
if [ "$failed" -eq 0 ]; then echo "all passed"; else echo "$failed failed"; fi
[ "$failed" -eq 0 ]
