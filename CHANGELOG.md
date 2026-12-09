# Changelog

## 1.0.2 — 2026-12-09

- **New: one instance only.** A second launch (window or `-Tray`) now exits and brings the running window forward. Before, two copies could run, and each ran its own 10-second watcher, so they could fight over ICS.
- **New: the saved target adapters are selected at startup**, not only the source adapter.
- **New: the window also writes `apply.log`.** Before, only tray and headless modes wrote the file, so a problem seen in the window left no record.
- **New: Stop asks about the logon task.** Stopping sharing now asks first (window button and tray item). Yes deletes `ShareMyInternet-AutoApply` and sets `autoStart = false`; No keeps the task and `autoStart = true`, so sharing comes back after a reboot. Before, Stop deleted the task with no question.
- **New: the tray Stop item asks for confirmation**, like the button in the window.
- **New: a fixed IP on a target adapter needs your OK.** Start asks before ICS replaces a fixed address; the address is still restored on Stop when a backup exists.
- **New: the first tray start shows one tip** about the Windows 11 hidden-icons pane (flag `trayHint` in `config.json`).
- Code: one `config.json` write per Stop (was two), shorter IP-snapshot and merge helpers, and `Restore-PrivateAdapterIp` reuses the config it is given instead of reading the file again.
- `-TestConfig` now also checks the `trayHint` flag and old configs without a `dhcp` key.

## 1.0.1 — 2026-12-09

- **Fix: DHCP restore could be lost.** When sharing was started again while ICS already owned the target adapter, the program saved `192.168.137.1` (the address ICS sets itself) as the "original" address. Stopping sharing then pinned that address as a permanent static IP. `Capture-IpBackup` now merges with the earlier backup and `Get-SafeIpSnapshot` rejects ICS-owned and unusable values (treated as DHCP).
- **Fix: leftover static address on restore.** Restoring DHCP now removes static IPv4 addresses (not only `192.168.137.1`); restoring a static IP removes a leftover ICS address first.
- **Fix: stale backup after a good restore.** `ipBackup` entries of adapters that are back on DHCP are cleared, so a later stop cannot restore a wrong address.
- **Fix: config values from older versions** (`dns` saved as an empty string, static IP without a prefix) are normalised before use.
- **Fix: selection was lost on refresh.** If no sharing is active, the adapter selection in the window is kept after Refresh or after a failed Start.
- **Fix: the window closed itself after Stop.** `Show-Gui` subscribed the `NetworkChange` events with PowerShell script blocks. Windows calls those blocks from a background thread that has no runspace, so PowerShell 5.1 stopped the whole process with no message (`PSInvalidOperationException` in `ScriptBlock.GetContextFromTLS`). The subscription is removed — the 10-second watcher already checks the network. A window-level exception guard now writes an error to the log instead of closing the window.
- **Fix: the window picked the wrong source adapter.** At startup the window took the first adapter with internet, not the source saved in `config.json`. When two adapters have internet, the highlighted `ต้นทาง (Public)` could be a different card than the saved one. The saved source is now used first (only if it has internet), and the first internet adapter is the fallback.
- **Fix: Stop could leave auto-restore on.** The Stop button saved `autoStart = false` only after the stop step succeeded. If that step threw an error, `config.json` kept `autoStart = true`, so the logon task could turn sharing back on after a reboot. The save now runs in `finally`, so it always happens (window button and tray menu).
- `-TestConfig` now also tests the IP-backup rules (ICS address, empty DNS, missing prefix, merge order).

## 1.0.0 — 2026-11-14

- **GUI (Thai/English toggle 🌐)**: adapter table with per-adapter internet detection, source/target role selection, live log box
- **Windows ICS apply/stop** with automatic recovery from the ICS service wedge (`0x80040201`) by restarting `SharedAccess`
- **Auto-restore after reboot**: logon Scheduled Task (highest privileges, auto-restart on failure, no time limit) running tray mode
- **Self-healing tray watcher**: checks every 10 s and re-applies the saved config when the network changes or sharing disappears; 🟢/🔴 tray icon with live tooltip and quick actions
- **DHCP restore**: remembers the target adapter's original IP/DNS settings (`ipBackup` in config.json) and restores them when sharing stops
- Desktop shortcut support + generated app icon (`docs/app.ico`)
- Utility buttons: open log, open Network Connections, About
- `config.json` v2 format (adds `lang`, `ipBackup`; backward compatible with v1)
