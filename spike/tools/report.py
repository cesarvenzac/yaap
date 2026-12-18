#!/usr/bin/env python3
"""Summarise the log written by the yaap-spike hook (~/yaap-spike/events.jsonl).

    python3 spike/tools/report.py                 # table of hook calls
    python3 spike/tools/report.py --last 20       # only the 20 most recent calls
    python3 spike/tools/report.py --suggestions   # "always allow" suggestions seen
    python3 spike/tools/report.py --hosts         # how each app looks to the hook
    python3 spike/tools/report.py --fixtures DIR  # one payload file per event and tool

Uses only the standard library and runs on the python3 that comes with
Xcode's command line tools (3.9).
"""

import argparse
import json
import os
import re
import sys
from datetime import datetime, timezone

DEFAULT_LOG = os.path.join(os.environ.get("YAAP_SPIKE_DIR", os.path.expanduser("~/yaap-spike")), "events.jsonl")


def load_calls(path):
    """Pairs each 'start' record with the next 'end' record from the same process."""
    calls = []
    open_by_pid = {}
    with open(path, encoding="utf-8", errors="replace") as f:
        for number, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            try:
                rec = json.loads(line)
            except json.JSONDecodeError:
                print("warning: line %d is not valid JSON, skipped" % number, file=sys.stderr)
                continue
            if rec.get("phase") == "start":
                call = {"start": rec, "end": None}
                calls.append(call)
                open_by_pid[rec.get("pid")] = call
            elif rec.get("phase") == "end":
                call = open_by_pid.pop(rec.get("pid"), None)
                if call is not None:
                    call["end"] = rec
    return calls


def host_app(start):
    """Name of the app the session runs in: from the parent process chain,
    then from environment clues the hook recorded."""
    ancestors = start.get("ancestors") or []
    env = start.get("env") or {}
    # Farthest parent first: the Desktop app runs its own Claude Code packaged
    # as a nested "claude.app", so the nearest .app is not the host.
    for proc in reversed(ancestors):
        match = re.search(r"/([^/]+)\.app/", proc.get("comm", ""))
        if match:
            return match.group(1)  # outermost .app in the path, e.g. "Visual Studio Code"
    if env.get("TERM_PROGRAM"):
        return re.sub(r"\.app$", "", env["TERM_PROGRAM"])
    for key in ("__CFBundleIdentifier", "CLAUDE_CODE_ENTRYPOINT"):
        if env.get(key):
            return env[key]
    if ancestors:
        return os.path.basename(ancestors[-1].get("comm", "")) or "?"
    return "?"


def what(payload):
    """The detail that matters for each kind of event."""
    event = payload.get("hook_event_name", "")
    if payload.get("tool_name"):
        return payload["tool_name"]
    if event == "Notification":
        return payload.get("notification_type") or (payload.get("message") or "")[:40]
    if event == "SessionStart":
        return payload.get("source", "")
    if event == "SessionEnd":
        return payload.get("reason", "")
    return ""


def outcome(call):
    end = call["end"]
    if end is None:
        return "no end record (killed hard, or still running)"
    result = end.get("result", "")
    output = end.get("output")
    if isinstance(output, dict):
        spec = output.get("hookSpecificOutput", {})
        decision = spec.get("decision")
        if isinstance(decision, dict):
            behavior = decision.get("behavior", "?")
            if decision.get("updatedPermissions"):
                behavior += " + always"
            return "decided: " + behavior
        if spec.get("permissionDecision"):
            answered = (spec.get("updatedInput") or {}).get("answers")
            return "decided: " + spec["permissionDecision"] + (" with answers" if answered else "")
    return result


def local_time(stamp):
    try:
        moment = datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        return moment.astimezone().strftime("%H:%M:%S")
    except (TypeError, ValueError):
        return "?"


def print_table(calls):
    headers = ["time", "app", "event", "what", "role", "mode", "outcome", "secs"]
    rows = []
    for call in calls:
        start = call["start"]
        payload = start.get("payload") or {}
        end = call["end"] or {}
        rows.append([
            local_time(start.get("t")),
            host_app(start),
            payload.get("hook_event_name", "?"),
            what(payload),
            start.get("role", ""),
            start.get("mode", ""),
            outcome(call),
            str(end.get("seconds", "")),
        ])
    widths = [max(len(h), *(len(r[i]) for r in rows)) if rows else len(h) for i, h in enumerate(headers)]
    widths = [min(w, 48) for w in widths]
    line = "  ".join(h.ljust(w) for h, w in zip(headers, widths))
    print(line)
    print("-" * len(line))
    for r in rows:
        print("  ".join(c[:w].ljust(w) for c, w in zip(r, widths)))


def print_suggestions(calls):
    seen = 0
    for call in calls:
        payload = call["start"].get("payload") or {}
        if payload.get("hook_event_name") != "PermissionRequest":
            continue
        seen += 1
        print("%s  %s" % (local_time(call["start"].get("t")), payload.get("tool_name", "?")))
        suggestions = payload.get("permission_suggestions")
        if not suggestions:
            print("    (no permission_suggestions)")
        for s in suggestions or []:
            print("    " + json.dumps(s))
    if not seen:
        print("No PermissionRequest calls in the log yet.")


def print_hosts(calls):
    """For each app seen, the clues from its most recent hook call."""
    home = os.path.expanduser("~")
    latest = {}
    for call in calls:
        latest[host_app(call["start"])] = call["start"]
    if not latest:
        print("No calls in the log yet.")
    for app, start in latest.items():
        print("== %s  (last seen %s)" % (app, local_time(start.get("t"))))
        env = start.get("env")
        if env is None:
            print("   env: not recorded (plugin older than 0.0.2)")
        else:
            for key, value in env.items():
                if key != "names":
                    print("   env %s = %s" % (key, value))
            print("   env names: %s" % ", ".join(env.get("names", [])))
        for proc in start.get("ancestors") or []:
            print("   parent: %s" % proc.get("comm", "").replace(home, "~"))
        print()


def safe(name):
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", name) or "none"


def write_fixtures(calls, directory):
    os.makedirs(directory, exist_ok=True)
    counts = {}
    for call in calls:
        payload = call["start"].get("payload")
        if not isinstance(payload, dict):
            continue
        key = "%s-%s" % (safe(payload.get("hook_event_name", "unknown")), safe(what(payload)))
        counts[key] = counts.get(key, 0) + 1
        if counts[key] > 3:
            continue  # three examples of each kind are plenty
        path = os.path.join(directory, "%s-%d.json" % (key, counts[key]))
        with open(path, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2, ensure_ascii=False)
            f.write("\n")
    print("Wrote fixtures to %s" % directory)
    print("They contain real paths, commands and file contents: scrub them before sharing or committing.")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--log", default=DEFAULT_LOG, help="log file (default: %(default)s)")
    parser.add_argument("--last", type=int, help="only the N most recent calls")
    parser.add_argument("--suggestions", action="store_true", help="show permission_suggestions from PermissionRequest calls")
    parser.add_argument("--hosts", action="store_true", help="show how each app looks to the hook (parents, environment)")
    parser.add_argument("--fixtures", metavar="DIR", help="write payloads as JSON files into DIR")
    args = parser.parse_args()

    if not os.path.exists(args.log):
        print("No log at %s yet. Is the yaap-spike plugin installed, and did a session start since?" % args.log)
        return 1
    calls = load_calls(args.log)
    if args.last:
        calls = calls[-args.last:]
    if args.fixtures:
        write_fixtures(calls, args.fixtures)
    elif args.hosts:
        print_hosts(calls)
    elif args.suggestions:
        print_suggestions(calls)
    else:
        print_table(calls)
    return 0


if __name__ == "__main__":
    sys.exit(main())
