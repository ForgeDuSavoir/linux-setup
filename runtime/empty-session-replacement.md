# Replace the empty current session when starting another

Applies to `session-desktop start --neutral`
and `start --project NAME` (the menu's existing start path), not direct core API,
Switch, explicit Deactivate, arbitrary inactive sessions or new-workspace shortcuts.
The core remains independent and unchanged. No QML change/reload is required.

1. Capture the active UUID from the initial session list, only if the displayed
   ordinary workspace belongs to it. Preserve the original ownership snapshot;
   empty-workspace cleanup must not conceal windows arriving in an old workspace.
2. Start the requested session through the public API, validate acknowledgement,
   allocate/select its workspace as before. No old-session emptiness probe yet.
3. For distinct old/new UUIDs, confirm target workspace active, no visible special,
   and fresh core list contains/activates the acknowledged new UUID.
4. If the old UUID remains open, perform **one** session-emptiness check via the
   same shared helper as guarded manual stop: no clients in *any* original owned
   ordinary workspace or UUID-scoped special slot, including hidden scratchpads.
   Occupied -> retain without error. No previous active UUID -> no auto-stop.
5. If empty, stop only that old UUID once; verify stop acknowledgement and fresh
   core outcome (old absent, new still active), remove obsolete ownership/preference
   metadata using the existing cleanup. Return the original new-session reply.

A failed/uncertain start or unsuccessful desktop confirmation never authorizes
old-session stop. A window arriving before the post-focus check preserves the old
session, including in another previously empty workspace. Switching to an already
open session does not retire anything. No window move/adoption, old workspace
reuse, persistent history/profile deletion, background sweep or new daemon.
A stop rejection/unknown acknowledgement is an action error, not an undo of the
already opened session; no retry or automatic rollback. The GUI/client APIs do not
provide a transaction locking window arrival together with logical stop: a later
arrival after the final emptiness sample remains a concurrency limitation.
Normal manual stop retains its existing survivor/last-session policy.

## Installation and tests

Use `python3 runtime/install_desktop.py --apply --movement-only` to update the native helper without reloading Quickshell. `bash runtime/check.sh` covers empty and occupied sessions, hidden scratchpads, late windows, failed focus and uncertain stop using private state, fake native tools and a private core.
