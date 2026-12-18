# yaap-spike

The Phase 0 test kit for Yaap, as a Claude Code plugin. It records every hook call it receives to `~/yaap-spike/events.jsonl`. Depending on `~/yaap-spike/mode` (`log`, `hold N` or `popup`), it also holds permission requests or answers them and Claude's questions with a plain macOS dialog.

It is for development only, not the Yaap app. The log contains commands, file contents and paths from your sessions, so keep it local. Setup, experiments and the results table are in [../README.md](../README.md).

Install (Claude Code 2.1.275 or later):

```
/plugin install yaap-spike --marketplace cesarvenzac/yaap
```
