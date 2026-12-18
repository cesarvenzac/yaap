# windows/ (Phase 4)

This will hold the Yaap Windows app: WinUI 3 (C#), a topmost no-activate tool window with Mica, a tray icon, and the bridge over a named pipe. Claude Code on Windows runs hooks in Git Bash, or PowerShell when Git Bash is missing, so the plugin calls `yaap-bridge.exe` in exec form to skip the shell.
