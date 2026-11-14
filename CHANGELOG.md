# Changelog

## 1.0.0 — 2026-11-14

- **GUI (Thai/English toggle 🌐)**: adapter table with per-adapter internet detection, source/target role selection, live log box
- **Windows ICS apply/stop** with automatic recovery from the ICS service wedge (`0x80040201`) by restarting `SharedAccess`
- **Auto-restore after reboot**: logon Scheduled Task (highest privileges, auto-restart on failure, no time limit) running tray mode
- **Self-healing tray watcher**: checks every 10 s and re-applies the saved config when the network changes or sharing disappears; 🟢/🔴 tray icon with live tooltip and quick actions
- **DHCP restore**: remembers the target adapter's original IP/DNS settings (`ipBackup` in config.json) and restores them when sharing stops
- Desktop shortcut support + generated app icon (`docs/app.ico`)
- Utility buttons: open log, open Network Connections, About
- `config.json` v2 format (adds `lang`, `ipBackup`; backward compatible with v1)
