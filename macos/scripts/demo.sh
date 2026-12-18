#!/bin/bash
# demo.sh: sends sample cards to the running Yaap app through the real
# bridge, the way Claude Code's hooks would, and prints what Claude Code
# would get back. Nothing reaches Claude: use it to look at the panel.
#
#   macos/scripts/demo.sh            one of each card (queued)
#   macos/scripts/demo.sh bash       just one: bash | edit | write | fetch | mcp | question
#   macos/scripts/demo.sh stop       a Stop event for the demo session (withdraws its cards)
#
# Uses ~/Library/Application Support/Yaap/bin/yaap-bridge, which the app
# links when it starts; YAAP_BRIDGE overrides it. Runs on /bin/bash 3.2.

set -u

bridge="${YAAP_BRIDGE:-$HOME/Library/Application Support/Yaap/bin/yaap-bridge}"
if [ ! -x "$bridge" ]; then
  echo "No bridge at $bridge. Start Yaap first (it links the bridge there)." >&2
  exit 1
fi

session='"session_id":"yaap-demo-session","cwd":"/Users/you/demo","permission_mode":"default"'

payload() {
  case "$1" in
    bash) echo '{'"$session"',"hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"git log --oneline -20 | grep -i panel && find . -name \"*.swift\" -newer project.yml -print0 | xargs -0 wc -l","description":"List recent panel commits and count lines in changed Swift files"},"permission_suggestions":[{"type":"addRules","rules":[{"toolName":"Bash","ruleContent":"git log --oneline -20"}],"behavior":"allow","destination":"localSettings"},{"type":"setMode","mode":"acceptEdits","destination":"session"}]}' ;;
    edit) echo '{'"$session"',"hook_event_name":"PermissionRequest","tool_name":"Edit","tool_input":{"file_path":"/Users/you/demo/Sources/Greeting.swift","old_string":"let greeting = \"Hello\"\nprint(greeting)","new_string":"let greeting = \"Hello, Yaap\"\nprint(greeting)\nprint(\"Bye\")"}}' ;;
    write) echo '{'"$session"',"hook_event_name":"PermissionRequest","tool_name":"Write","tool_input":{"file_path":"/Users/you/demo/NOTES.md","content":"# Notes\n\nOne\nTwo\n"}}' ;;
    fetch) echo '{'"$session"',"hook_event_name":"PermissionRequest","tool_name":"WebFetch","tool_input":{"url":"https://example.com/docs/getting-started","prompt":"Summarise the setup steps"},"permission_suggestions":[{"type":"addRules","rules":[{"toolName":"WebFetch","ruleContent":"domain:example.com"}],"behavior":"allow","destination":"userSettings"}]}' ;;
    mcp) echo '{'"$session"',"hook_event_name":"PermissionRequest","tool_name":"mcp__github__create_issue","tool_input":{"owner":"you","repo":"demo","title":"The panel is great","labels":["feedback"]}}' ;;
    question) echo '{'"$session"',"hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_use_id":"toolu_yaap_demo","tool_input":{"questions":[{"question":"Which colour should the panel use?","header":"Colour","multiSelect":false,"options":[{"label":"System accent","description":"Follow your macOS accent colour"},{"label":"Orange","description":""}]},{"question":"Which corners should it snap to?","header":"Corners","multiSelect":true,"options":[{"label":"Top right","description":""},{"label":"Bottom right","description":""},{"label":"Top left","description":""}]}]}}' ;;
    *) return 1 ;;
  esac
}

send() {
  name="$1"
  command=permission
  [ "$name" = question ] && command=question
  (
    # Pretend to be the Desktop app: the bridge takes questions only there.
    out="$(payload "$name" | CLAUDE_CODE_ENTRYPOINT=claude-desktop "$bridge" "$command")"
    echo "[$name] Claude Code gets: ${out:-nothing (it would ask as usual)}"
  ) &
  sleep 0.3 # keep the queue in order
}

case "${1:-all}" in
  all)
    for name in bash edit write fetch mcp question; do send "$name"; done
    echo "Sent 6 cards. Answer them in the panel; '$0 stop' withdraws the rest."
    wait
    ;;
  stop)
    echo '{'"$session"',"hook_event_name":"Stop"}' | "$bridge" event
    echo "Sent Stop for the demo session."
    ;;
  *)
    if ! payload "$1" > /dev/null; then
      sed -n 2,11p "$0" | sed 's/^# \{0,1\}//'
      exit 2
    fi
    send "$1"
    wait
    ;;
esac
