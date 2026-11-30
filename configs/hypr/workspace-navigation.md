# Workspace navigation

Hyprland workspace ownership and navigation are desktop policies in `linux-setup`, separate from the Session Manager core. Each project or Neutral session owns an ordered list of ordinary workspaces. The unowned desktop is not a Neutral session.

## Shortcuts and bar

| Action | Behavior |
| --- | --- |
| **SUPER+S** | Cycle ordinary workspaces of the displayed owner in order, wrapping at the end. A visible scratchpad is hidden on the first press instead. |
| **SUPER+Shift+S** | [Move the focused window](../../runtime/shift-s.md) to the next same-owner workspace. At the end, split a shared workspace or wrap a lone window; with a visible scratchpad, move its focused window to the ordinary workspace. |
| **SUPER+Shift+B/P/E/Enter/D/Y/O** | [Create a fresh workspace after the current one](../../runtime/new-workspace-launch.md) and request a contextual launch. The application may reuse an existing window. |
| **SUPER+Q** | [Close the confirmed visible window](#guarded-superq), or request a protected stop if the entire displayed session is empty. |

**SUPER+Tab** and **SUPER+Shift+Tab** are not bound. The bar shows occupied numbered scratchpads of the current owner, then ordinary workspace dots in metadata order. The global scratchpad is not a numbered tile. Clicks carry a real workspace ID or scratchpad slot and are refused if the source context changed. A visible empty ordinary workspace stays reachable; cleanup does not remove another monitor's visible workspace.

## Stable IDs and cleanup

Desktop metadata v3 in `$XDG_RUNTIME_DIR/hyprland/workspace-columns.json` stores `order` (ordinary IDs), `owners` (ID to UUID or `neutral`), `preferred` (owner to ID), and `next_id` (allocation cursor). `workspace-columns.lock` guards mutations. `neutral` is the internal unowned marker; scoped scratchpads use `special:sm-<UUID>-<slot>`, unowned ones use `special:session-*`, and `special:global` stays shared.

Hyprland 0.57 omits numeric IDs for special workspaces. They are excluded from ordinary workspace enumeration before ID validation, even when a scratchpad is hidden. Scratchpad visibility and window membership are still checked separately by name.

IDs are not positions. Insertion allocates a fresh ID without renumbering existing workspaces. The cursor advances even if fresh focus is uncertain. Native guards validate focus, owner context and target before dispatch; uncertainty never authorizes replay or speculative adoption. When an active workspace empties, cleanup prefers a previous occupied workspace of the same owner, then a next one. It never switches to another session just to remove an empty workspace. An empty workspace can be removed when left; cleanup does not stop its logical session. [Close events](../../runtime/close-events.md) wait for the affected window outside the desktop lock.

## Guarded SUPER+Q

The binding passes the ordinary workspace ID present at keypress to `session-desktop close ID`. It closes only a confirmed mapped window on the visible ordinary workspace or an allowed visible scratchpad. The Lua guard rechecks the window address, focus and visibility before a normal close. A stale keypress cannot close a window on a different workspace after a session switch.

With no visible target, Q can stop a UUID-backed session only if all of its ordinary workspaces and scoped scratchpads are empty. An empty unowned desktop is a no-op. For explicit close-and-stop of an occupied session, use the [session menu](../../runtime/menu-stop.md).

## Graphical session stop

The last logical session is protected. Stopping the active session selects the next survivor in opening order (with wrap), confirms its focus and logical selection, then rechecks the outgoing session for windows before stopping it. Stopping an inactive session keeps the current selection. A failed or uncertain action is not automatically replayed or rolled back. Direct core stop and explicit **Deselect session** are separate operations.

## Legacy metadata

The v2-to-v3 projection maps each old row to its real ordinary workspace ID, preserving owner and column/row order. It uses the remembered row for the owner's preference when available and discards isolation origins. The projection does not move windows, rename scratchpads, change focus, or mutate core state. Read-only calls can project legacy data without saving it; an installer requiring v3 may refuse unmigrated metadata. With no metadata, discovered workspaces are unowned, not adopted by the active session.

## Installation and tests

Use the [desktop coordinator](../../runtime/R8-deployment.md) for compatible helpers, bindings and shell configuration. For an existing compatible setup, `--apply --movement-only` updates movement without restarting Quickshell. Full UI changes require approval for restart and in-memory history loss. `bash runtime/check.sh` exercises navigation, stop and bar guards with private state and fake compositor calls.
