# Legacy workspace-launch command

`workspace-controller create-empty-and-launch` remains available for compatibility. It has no default keyboard binding: **SUPER+Tab** and **SUPER+Shift+Tab** are unbound. For current shortcuts, see [new-workspace launches](new-workspace-launch.md) and [window movement](shift-s.md).

## Behavior

- Occupied ordinary workspace: allocate a fresh ID in the same owner, focus it,
  finalize desktop metadata, confirm it with Hyprland, then open the contextual menu.
- Empty workspace: retain existing previous-same-owner navigation; no menu.
- Visible scratchpad: retain hide-first behavior; no creation/menu.
- Failure, uncertain reply or unsuccessful confirmation: no menu or automatic retry.
- Menu cancellation/failure leaves the created workspace; no automatic undo/stop.

The old `create-empty` action is unchanged and remains available without a menu.
The command does not change the core session lifecycle.

## Explicit compositor acknowledgement, no delay

Existing guarded Lua performs fresh-ID collision checking and workspace focus.
After its synchronous reply and metadata cleanup, one **readonly Lua eval** checks:
the target exists, `hl.get_active_workspace().id` matches, and
`#hl.get_workspace_windows(target) == 0`. Error/nonzero/native transport failure
aborts before menu invocation. Creation and confirmation are two sequential IPC
requests, not a guessed sleep, polling loop, animation timer or global event hook.

Only the actual fresh-creation branch returns an internal
`{workspace_id, owner}` outcome. The CLI drops the controller/LockedStore before
exec-replacing itself with the absolute installed launcher:

```text
session-app-launcher --expected-workspace ID OWNER
```

The workspace lock is never held/inherited while Rofi or launcher queries run.
A readonly launcher capability check before workspace IO refuses an old/missing
launcher; no workspace is created when the required interface is absent.

## Expected context guard and history

The launcher accepts only a positive bounded workspace ID and canonical UUID
owner (or literal `neutral` for unowned). Its existing confirmed core/metadata/
monitor snapshot additionally checks exact workspace, owner and absence of a
special workspace, both during snapshot/revalidation and immediately before Rofi.
Selection revalidation checks them again before GTK/Gio invocation.

Navigation concurrent with these checks cancels the request rather than focusing
back, adopting windows or launching on a knowingly different workspace. An
already-visible Rofi menu is not continuously supervised/closed on every event;
a changed context is refused when selecting. There is no atomic transaction
between independent context checks and GUI mapping/launch: later races remain
possible, and this is not a guarantee that rendering/animations have finished.

The legacy command reads existing ranking, but **only ordinary SUPER+D selections
update history**. Guarded launches pass no store to the launch/
publication path. Browser still bypasses all history IO, locks and exclusions.

## Compatibility and tests

The command requires the installed launcher to support `--expected-workspace`; missing capability is refused before workspace creation. `bash runtime/check.sh` retains isolated regression coverage. Install compatible helpers through the [desktop coordinator](R8-deployment.md); no keybinding is added by this procedure.
