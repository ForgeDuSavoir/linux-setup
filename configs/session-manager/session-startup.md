# Empty session state and chooser at Hyprland login

## Login policy

Each new compositor instance (boot or graphical logout/login) forgets the previous
open logical sessions through the public core API, verifies zero sessions and no
active UUID, and starts Quickshell with a one-shot request to show the chooser.
**No automatic Neutral-1, project, app, focus switch or extra workspace is created.**
The user may select a project, deliberately start Neutral, or close the menu and
remain on the unowned desktop. Existing ordinary windows remain unowned; they
are not closed/moved/adopted.

The core's persistence/API is unchanged. This is downstream new-login policy,
not an ExecStartPost action: core/bar/config reload never authorizes another reset.
The `hyprland.start` hook and missing-helper plain Quickshell fallback remain.

## Initialization and readiness

The existing bounded readonly registration/IPC/core readiness checks, exactly-one
compositor/monitor guard, scoped-scratchpad refusal, private raw state/core backup,
desktop lock and guarded stop acknowledgements remain. The previous owners/
allocator are not inherited across compositor signatures. Current ordinary IDs
are projected as unowned; the active ordinary workspace stays unchanged.

After stopping only the captured old instances, require an empty/no-active core
reply and unchanged ordinary workspace/no visible special workspace. Unexpected
concurrent state is reported, never repaired or deleted. No mutating call is
retried after an uncertain acknowledgement. Failed initialization still exposes
the recovery bar once; manual SUPER+ESC remains available.

The earlier late-registration `hyprctl instances -j` malformed-JSON fix remains:
[R3 readiness diagnosis/tests](../../runtime/R3-startup.md).

## Once-per-instance marker and menu handoff

`${XDG_RUNTIME_DIR}/hyprland/session-startup.json` remains schema 1, protected by
the existing workspace lock:
- Write `initializing` before the attempt; successful empty startup writes
  `ready` with **`startup_menu: "pending"`**, not a session UUID.
- Ready/deferred same-login startup reentry does nothing and starts no extra bar.
  Failed/initializing reentry remains blocked. Different signature permits a new
  startup. Installers preserve existing same-signature markers, including failure.
- Quickshell's actual SessionMenu component starts a Process invoking
  **`session-startup --claim-menu`**. This mode only validates/claims the marker:
  no initializer, native/core queries, workspace changes, backup or bar launch.
- Only a matching-instance ready/pending request becomes `consumed`, durably
  under the lock, before returning `{"show":true}`. Missing/legacy/deferred/
  failed/initializing/wrong-instance/consumed markers return false unchanged.
  Malformed requests or failed publication return errors, never authorization.
- After a true reply, the menu discards in-flight old status and waits for a fresh
  confirmed empty/unowned snapshot. It calls its own `showMenu()` directly, with
  project search focused. No startup IPC availability race or fixed-delay timer.
  A manually opened menu or user-created session takes precedence.
- Closing/Escape and later polls/reloads/restarts do not reopen the request.
  SUPER+ESC is always an explicit manual alternative.

This is **at-most-once automatic presentation**, not a transaction with GUI
mapping. A crash after durable consumption but before showing can lose the
automatic opening; no potentially destructive initialization is replayed to fix
that. Startup errors do not manufacture ready menu requests.

## Deployment and compatibility

Use the full coordinated deployment to publish matching startup ELF and QML:
```sh
python3 runtime/install_desktop.py --apply --allow-notification-history-reset
```
The explicit flag requires user consent to Quickshell restart/RAM notification
history loss. Reduced/helper-only deployment does not activate the UI integration.
The normal configuration route uses the same coordinator; do not manually copy
QML or run the initializer to test this on current sessions.

The startup policy takes effect at the next graphical login. Applying the configuration does not reset the current login.

## Test without affecting a live login

Run `bash runtime/check.sh` from the repository root. It includes startup readiness, concurrent menu claims, and reentry tests with private state and a private core. The offscreen chooser test uses Quickshell and the real claimant on a private D-Bus. Use the fixtures, not the live `session-startup` initializer, to check a reset.
