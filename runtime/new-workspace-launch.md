# Shift application shortcuts — fresh workspace, then contextual launch

## Contract

SUPER+Shift+B/P/E/Enter/D/Y/O invoke `workspace-controller open-new` with `browser`, `pi`, `files`, `terminal`, `apps`, `youtube`, or `obsidian`, respectively. See [YouTube and Obsidian](shift-youtube-obsidian.md) for their additional guards.

Each valid request allocates a **fresh** ordinary workspace, including when the
source is already empty. Insert directly after the source in metadata order,
retain its exact UUID owner (or unowned `neutral`), focus and confirm it empty.
Ordinary empty-workspace cleanup remains; an empty source may disappear on leaving.
No logical session is started, stopped or transferred. No window is moved/adopted.
A visible scratchpad, unknown context or multiple monitors refuses the request:
hide the scratchpad explicitly before using these shortcuts.

## Shared orchestration and guards

`new_workspace.rs` owns the fixed set of targets; no command string/user shell
parser, new daemon or registry. Before creation:
- Require absolute HOME/runtime, fresh confirmed desktop/core context, one ordinary
  monitor, matching owner metadata and repeated stable status.
- Prepare existing files/Pi routing and freeze the directory dev/inode; Pi keeps
  native `--continue`, the existing Agora fallback and its captured notification
  origin. Files retains the project-or-HOME fallback policy.
- Check required executables/capabilities. The app menu needs the existing
  `[expected-workspace-v1]`; browser requires `[expected-browser-v1]`. Missing/old
  helpers fail before allocating a workspace.
- Recheck the captured workspace/context after planning. Under the desktop lock,
  reread metadata, require the captured source/owner, reserve a fresh ID and
  publish the existing metadata schema. In the same Lua evaluation as fresh
  focus, reject changed source, visible special workspace, multiple monitors and
  target collisions. No polling, fixed delay or mutation retry.
- Confirm the target exists/active/empty after metadata finalization, release the
  lock, then verify fresh core/desktop ownership again. Do not focus back on a
  failed check. Files/Pi recheck pinned directories and expected context directly
  before launch.

App/browser exec-replace the controller with the existing expected-workspace
launcher. Its additional pre-menu/pre-selection/desktop-token checks remain.
The controller appends `~/.local/bin` to that child's PATH if absent (plain B/D
previously obtained it via a login shell), preserving literal desktop Exec/TryExec
lookup without evaluating a shell command. Pi/files/terminal use literal argv. Application children do not inherit `HL_INITIAL_WORKSPACE_TOKEN`, which could otherwise place a new window back on the source workspace. The parent environment and plain shortcuts are unchanged.
Only plain SUPER+D records statistics. Shift+D reads ranking but publishes no
usage event. Shift+B, like B, does no history/store/lock/Git-exclusion work.

## New-window requests and limits

- **Terminal:** existing `kitty` command, normal independent window.
- **Pi:** existing `launch-terminal-command DIRECTORY env ORIGIN pi --continue`.
  It resumes by directory, not UUID; no new conversation/concurrency registry.
- **Files:** always one literal `xdg-open ABSOLUTE_DIRECTORY`; the system selects
  its default file manager. No MIME-ID specialization, Thunar binary/flag or
  dependency. A default manager may reuse a window/tab according to its settings.
- **Browser:** a guarded Firefox launch uses the selected desktop entry's declared
  `new-window` action if present. Otherwise keep the literal installed/project
  Exec path, not a rewritten command. Existing project Firefox wrapper already
  requests a new window and retains its UUID/profile/`--no-remote` policy.
  Custom overrides and profile exclusivity can still reuse/refuse a window.
- **Apps:** preserve normal arbitrary desktop-entry behavior; not every application
  offers a new-window interface.

This confirms context before dispatch, not an atomic transaction with later GUI
mapping. A later navigation, app-specific routing, single-instance reuse, browser
profile locking or application failure cannot be repaired by moving windows.
Cancel/failure leaves the new workspace (ordinary cleanup when subsequently left);
no automatic rollback, return-focus, retry or session stop. A GIO desktop action
has no synchronous application-success acknowledgement.

## Installation and tests

Install the matching launcher and, for Shift+O, the matching Obsidian helper before updating the native cohort and bindings:

```sh
CARGO_NET_OFFLINE=true bash configs/session-manager/install_app_launcher.sh --apply
python3 runtime/install_obsidian.py --apply
python3 runtime/install_desktop.py --apply --movement-only
```

These are separate installer operations, not a transaction. Capability checks prevent a guarded launch through an incompatible helper. Use [coordinator recovery](R8-deployment.md) for the native cohort. Movement-only does not restart Quickshell.

`runtime/tests/test_new_workspace.py`, included in `bash runtime/check.sh`, exercises all targets with private state, fake apps, generated Lua and private D-Bus. It checks context changes, lock release, launch arguments, token removal, and no usage writes. It does not measure real window placement or GUI latency.
