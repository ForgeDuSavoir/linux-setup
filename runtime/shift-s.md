# SUPER+Shift+S — next workspace or tail split/wrap

The `move-next` command backs this shortcut. Only the same owner's explicit metadata order matters (UUID or unowned `neutral`),
not numeric IDs, other sessions' workspaces or window origins.

- A next workspace exists: move the captured focused window there and follow,
  preserving previous behavior.
- Source is the owner's last workspace and contains more than one window:
  allocate a fresh workspace immediately after it, same owner, move/follow there.
- Last workspace contains exactly one window: move/follow to the owner's first
  workspace; existing cleanup drops the emptied source. If first == last, no-op.
- With a scratchpad visible, move only its focused window onto the current
  ordinary workspace, without allocating a new one. An empty scratchpad, or
  ordinary-window focus behind it, is a no-op. The move revalidates focus,
  source and destination in the same Lua dispatch under the desktop lock.
- With no scratchpad and no ordinary focused window: no-op as before.

Tail branch revalidates source workspace, captured window still in that source,
active workspace and shared/singleton count in the same Lua eval as movement.
Fresh target collision and existing target disappearance are refused. No sleep,
new daemon, core session lifecycle change, owner transfer or mutation retry.
Existing reservation/error handling is retained; a lost native acknowledgement
may have committed movement, is never replayed and does not authorize repair.

## Installation and tests

Use `python3 runtime/install_desktop.py --apply --movement-only`. Run `bash runtime/check.sh` for successor, split, wrap, scratchpad return and stale-context checks using fake compositor state and generated Lua.
