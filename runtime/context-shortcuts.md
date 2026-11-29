# Context shortcuts: Y / O / physical sleep key

## Policy

- SUPER+Y: `session-app-launcher --youtube`, same confirmed context/catalog/entry
  integrity checks as the browser. Prefer exactly one eligible **project** override
  named youtube.desktop / youtube-fds.desktop / youtube-qmk.desktop. Ambiguous
  overrides refuse rather than choose a foreign account. Without a project override,
  send https://www.youtube.com/ to the contextual Firefox entry through GIO URI
  launching; preserve literal Exec/profile/field-code handling. No Rofi/history IO.
- SUPER+O: existing `session-obsidian`, exact registered project vault or Agora.
- XF86Sleep (emitted by some physical sleep keys): existing Control Center IPC, **only** when live
  logind properties HandleSuspendKey and HandleSuspendKeyLongPress both say ignore.
  Lua uses bounded readonly busctl probes at config load. Missing/error/other mode
  leaves this key unbound; no unsafe simultaneous suspend/Control Center action.

## Enable the physical sleep-key binding

From the repository root, as the graphical user:

```sh
sudo bash configs/logind/configure_sleep_key.sh && hyprctl reload
```

The targeted script installs only its logind drop-in, privately backs up any prior
file, reloads (never restarts) logind, and verifies effective short/long-press
properties. Other drop-ins/lid policy remain unchanged. The normal logind setup
also calls it; `configure_logind.sh --sleep-key-only` is a targeted route.
If another drop-in overrides ignore, fail and inspect; do not activate the binding.
Explicit suspend from menus remains available; this disables only the key action.

## Tests

From the repository root, run `python3 configs/session-manager/test-youtube-shortcut.py` for contextual YouTube routing and `python3 configs/logind/test_sleep_binding.py` for the sleep-key guard. The tests use fake browser and logind tools, not live settings.
