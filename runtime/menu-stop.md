# Close windows and stop a session from the menu

The existing menu Stop button calls `session-desktop menu-stop UUID`. Empty sessions go directly through protected stop; occupied sessions return a count and a snapshot token, not a close request. The menu warns about save dialogs and Confirm submits the exact snapshot. Hiding the menu or choosing another action clears the confirmation. Existing `stop`, SUPER+Q and the core protocol remain unchanged, including last-session protection.

The adapter enumerates ordinary workspaces owned by the session and its scoped scratchpads (even hidden); shared/global windows are excluded. Confirmation rechecks the exact snapshot under the workspace lock. In one Lua evaluation all targets are validated before dispatching any normal close, then each is rechecked before dispatch (address, mapped status, PID, workspace ID and name). No forced kill or rollback. Partial completion is possible if a dispatch fails.

A bounded ten-second observation of the requested addresses runs outside the shared lock. Esc can dismiss the menu to answer save prompts; it does not undo sent close requests. If windows remain at the deadline, leave the session open without retry. Then reacquire the lock and use existing protected stop with a fresh window check and normal survivor selection. New windows block stop. There is no transaction spanning compositor windows and core lifecycle, so a window arriving after the final check is still a race, as in manual stop.

## Installation and tests

Deploy the menu and native helper together through the [desktop coordinator](R8-deployment.md). Full activation requires approval to restart Quickshell and clear its in-memory history. Run `bash runtime/check.sh` for the isolated CLI and menu checks; they do not close live windows or exercise real save dialogs.
