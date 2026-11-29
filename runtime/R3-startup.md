# Per-compositor startup and installer administration

See the [login and chooser contract](../configs/session-manager/session-startup.md) for user-visible behavior. The `hyprland.start` hook invokes `session-startup` once for a new compositor instance. A config, core or shell reload is not a new login.

## Readiness and initialization

- Startup requires a nonempty instance signature (at most 512 Unicode characters) and records `initializing` under the desktop lock before any reset. Same-instance ready/deferred markers are no-ops; failed/initializing markers refuse reentry. Malformed markers do not authorize a reset.
- A bounded read-only compositor readiness check waits up to about ten seconds. Each instances/monitors probe gets at most two seconds, clamped to the remaining budget, with up to 100 ms between probes. Known registration gaps such as Hyprland's incomplete closing-bracket response, an empty instance list, unavailable monitor socket, empty monitors or active workspace ID zero are retryable. Unexpected malformed data, wrong/multiple instances and multiple monitors are hard errors.
- Require the matching compositor, a valid ordinary workspace, no UUID-scoped scratchpad windows and an available core. Core readiness has a separate bounded read-only budget. Archive the old ownership bytes and core projection to a private backup, then register existing ordinary workspaces as unowned without moving their windows.
- Stop only the captured old logical sessions, then confirm zero sessions, no active UUID, the same ordinary workspace and no visible special workspace. No new session, workspace or application is created. Mutating calls are never replayed after an uncertain response.
- On success write `ready` with `startup_menu: "pending"`. Quickshell calls `session-startup --claim-menu`, which owns only marker validation and consumption. It does not run the initializer or query the desktop/core. The menu waits for a fresh empty/unowned confirmation before showing.
- If initialization fails after the attempt is recorded, record `failed` and expose the recovery bar. A valid failed/initializing marker blocks repeat attempts. Missing permissions, corrupt state or failure to launch the bar are not covered by a once-only recovery guarantee.

Marker writes use private temporaries, fsync and atomic rename. Untrusted file types and redirected backup sources are refused. The backup is not a migration or an automatic rollback. Startup operations are not atomic with independent core clients or compositor changes; report uncertainty rather than attempting repairs.

## Pure administration ABI — protocol 1

`agora-desktop-admin` reads JSON stdin and emits one JSON value; no HOME/runtime
lookup, native/core calls, file writes or lock acquisition. Capabilities needs no
stdin, and `--version` is side-effect free. Other inputs are bounded at 4 MiB.

| Operation | Input | Output |
| --- | --- | --- |
| capabilities | none | version 1, runtime_version, core_protocol 3, desktop_schema 3, marker_schema 1, operation names |
| project-state | `{raw,existing_ids}` | validated v3 projection; existing_ids must be unique ordinary IDs |
| validate-state | `{state}` | original validated JSON, without writing/repairing it |
| defer-marker | `{instance,previous}` | `{changed,marker}`: same valid instance preserves its phase/extra fields exactly; missing/different instance proposes schema-1 deferred |

A failed/initializing same-instance marker is never hidden by installer defer.
Python installers retain the outer flock, read their files/native snapshot,
request these pure transformations and publish the returned values themselves.
This removes runtime imports without invoking a reset while already holding the
lock. No unsafe generic already-locked flag is introduced.

## Installation and tests

Use the [desktop coordinator](R8-deployment.md) to keep the native helper and chooser compatible. `--startup-only` is for a compatible native update; deploying chooser changes also requires the matching QML and approval for Quickshell restart.

`bash runtime/check.sh` covers late compositor registration, blocked reentry, concurrent claims, pure admin responses, and a private protocol-v3 core and offscreen chooser. Do not invoke the live initializer as a test.
