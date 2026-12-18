#!/bin/bash
# cards-log.sh: prints what happened to Yaap's cards, from the app's log:
# each card's arrival, how it ended (answered in Yaap, withdrawn because the
# session moved on, its bridge went away, Claude exited) and how long it
# waited. Panel lines say when the panel waited because the app that asked
# was in front, and when it showed. The lines hold no commands, paths or
# content.
#
#   macos/scripts/cards-log.sh          # the last 7 days
#   macos/scripts/cards-log.sh 1d       # the last day (any `log show --last` value)
#
# Only the installed app (process Yaap), not the test runs. Lines logged
# before the app used the `notice` level are gone. Runs on /bin/bash 3.2.

set -euo pipefail

since="${1:-7d}"
/usr/bin/log show --last "$since" --info --style compact \
  --predicate 'subsystem == "io.github.cesarvenzac.Yaap" AND (category == "cards" OR category == "panel") AND process == "Yaap"' \
  | sed -nE 's/^([0-9-]+ [0-9:]+)\.[0-9]+ .*\[io\.github\.cesarvenzac\.Yaap:cards\] /\1  /p; s/^([0-9-]+ [0-9:]+)\.[0-9]+ .*\[io\.github\.cesarvenzac\.Yaap:panel\] /\1  (panel) /p'
