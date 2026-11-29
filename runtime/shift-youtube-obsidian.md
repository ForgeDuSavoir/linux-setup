# SUPER+Shift+Y / SUPER+Shift+O — same-owner fresh workspace

These shortcuts use two guarded targets of [`workspace-controller open-new`](new-workspace-launch.md):
- `youtube`: shared contextual launcher with `--youtube --expected-workspace ID OWNER`.
- `obsidian`: prepare the existing helper's readonly `--print-uri`, then call its
  new internal `--expected-workspace ID OWNER --expected-uri URI` mode.

Always allocate after the current workspace, even when empty; retain exact UUID
owner or unowned scope, guarded focus/empty confirmation, release lock, then final
fresh expected-context validation. No sleep/timer, new session, window transfer,
statistics event or old `HL_INITIAL_WORKSPACE_TOKEN` inherited by application.

YouTube retains project override/otherwise contextual Firefox URI, now combining
its existing mode with expected-workspace selection guards. No history/Rofi work.
Its `[expected-youtube-v1]` capability is required before workspace mutation.
Obsidian's `[expected-vault-v1]` capability and a valid registered URI are required
before creation; the child re-resolves its normal project-vault/Agora route and
rejects changed URI/context before invoking the absolute graphical Obsidian.
Explicit ordinary URI/file openings and normal O behavior are unchanged.

Application-level reuse remains possible: Obsidian may activate an existing vault
window, and a web app/browser may reuse one. This is a launch request from the new
workspace, not guaranteed GUI mapping or automatic reassignment of existing windows.
Cancel/failure/context change leaves the new workspace; no rollback/focus repair.

## Installation and tests

Follow the [new-workspace installation procedure](new-workspace-launch.md#installation-and-tests) for the launcher, Obsidian helper and bindings. `bash runtime/check.sh` covers capability checks, missing or changed vaults and stale context using fake application launches.
