# Graphical session adapter

## Implementation

`desktop-tools/src/desktop.rs` reuses the R1 `Controller`/`LockedStore` for every
state operation. The CLI opens the existing workspace lock exactly once, then
calls library functions; it never spawns workspace-controller or takes another
workspace lock. `status` reads raw v2/v3 ownership without projecting/saving it,
including minimal legacy metadata. Missing/corrupt/unknown metadata and ambiguous
native context never trigger initialization, repair or a synthetic Neutral UUID.
As before, status may create/open the runtime directory and lock.

Commands: `start --neutral`, `start --project NAME`, `switch UUID`, `deactivate`,
`stop UUID`, `menu-stop UUID [TOKEN]`, `status`, `close [WORKSPACE_ID]`, and `--version`.
Arguments are parsed before lock/native/core IO; commands print one JSON reply
and errors use stderr/nonzero status. The version path needs no HOME/runtime.

`core.rs` invokes public `session-manager --json session ...` via literal argv,
respecting `SESSION_MANAGER_BIN` or the existing HOME default. Typed envelopes
cover nonempty session identities, membership/duplicates, closed launch sources,
active selection and session acknowledgements. Desktop `Owner` distinguishes
legacy Unowned, UUID-backed Session (including Neutral source) and Unknown. No
new registry, protocol, UUID allocation or core lifecycle policy is added.

`process.rs` adapts the already deployed launcher's direct-child IO pattern;
there is no crate/runtime dependency on its Gio/history/Git logic. Each core
request retains the **35 s** deadline; no mutating request is retried, including
lost/invalid JSON/acknowledgement or deadline expiry. Only the direct CLI helper
is killed and reaped on failure; no process-group or daemon kill.

Explicit fail-closed strengthening relative to Python:

- Core list must have a valid active field, distinct nonempty IDs and valid v3
  sources. Rows without source, unknown/extra source fields and empty project
  names fail before desktop mutation instead of relying on untyped partial data.
- Capture is bounded to **4 MiB per stdout/stderr stream**, matching the reviewed
  launcher transport pattern. Python capture had no bound. Limit failure is an
  uncertain result, not permission to retry. This is a local safety limit, not
  an upstream protocol/schema change.
- R1 filesystem protections remain in use. SessionId is a typed nonempty wire
  identity/membership check, not a replacement for core UUID generation or a
  security/authentication boundary. Unknown core response fields are retained
  in the JSON forwarded to clients; known source shapes are closed.

`SESSION_COLUMNS_SCRIPT` is deliberately no longer imported by the Rust adapter;
it was Python module-injection plumbing, not a runtime executable contract.
Native/core process injection remains possible via the existing PATH and
SESSION_MANAGER_BIN interfaces in private tests.

## Desktop policies

- Fresh session starts get a new empty UUID-owned workspace, never adopt windows;
  switch chooses preferred/existing owned workspace or allocates fresh if absent.
  Starting another session can [retire the previous one if empty](empty-session-replacement.md).
  Workspace cleanup alone does not stop the logical instance. Explicit deactivate
  selects the legacy unowned space without stopping instances.
- Graphical mutations still require one monitor; status can select the focused
  monitor (or the sole monitor fallback), checks native/logical owner and known
  session IDs, and conservatively marks ambiguous/stale scope unconfirmed.
- Protected stop refuses the last session, confirms the next survivor before stopping the active session, and rechecks the source for windows. Inactive stop leaves selection unchanged. The [menu stop flow](menu-stop.md) can request normal closes after explicit confirmation of the exact windows.
- Q uses the keypress workspace ID. Close is **explicitly addressed** and guarded
  by current workspace, special workspace, active address, mapped/visible flags
  and target workspace in one native Lua evaluation. An empty workspace with
  other owned/scoped windows cannot stop the session. An empty unowned desktop
  is a no-op; global/scoped scratchpads close only their confirmed visible target.
- Raw JSON status fields used by SessionService are retained, with the same
  displayed_context/context_confirmed fields. Installed Lua bindings still pass
  the frozen Q workspace, so a queued second Q cannot act on the survivor.

The adapter cannot make core and compositor operations atomic. An uncertain result may leave their views mismatched; report it rather than replay or repair it automatically.

## Installation and tests

Use the [desktop coordinator](R8-deployment.md) to install compatible helpers and graphical configuration. `bash runtime/check.sh` exercises literal argv, typed response validation, core timeouts, stop and close guards, and differential fixtures. Private-core tests require a protocol-v3 executable but use a private daemon and socket. They never start or upgrade the live service.
