# Close-event handling

The Hyprland close callback can fire before the window is marked unmapped. It passes `closed-event WS ADDRESS EPOCH` with scalar values, not a retained native window object.

The worker captures owner metadata briefly under the common lock, then releases
it. Bounded readonly queries wait only for the **captured address** to disappear,
never for unrelated windows. Another window on that workspace returns immediately.
A moved closing address returns without action. A remaining address is sampled
at 25 ms intervals with a two-second budget; each subprocess deadline uses the
remaining budget, and direct children are killed/reaped by the existing transport.
These waits/child deadlines never hold the shared desktop lock.

After settlement, reacquire the lock and revalidate owner, address absence and live
clients. The locked closed handler performs a single fresh occupied-workspace
snapshot, with **no sleep/polling**. Existing previous/same-owner occupied fallback
and metadata cleanup remain; no core session lifecycle action or owner transfer.
Legacy `closed WS` remains a nonwaiting single-snapshot compatibility command.

A compositor-local navigation epoch increments on every workspace.active and each
config reload. Old/duplicate workers are rejected, including navigation away and
back to the same workspace. Final focus Lua atomically checks epoch, active source,
no special workspace, single monitor, empty source and existing occupied target.
Preferred metadata is updated only after a successful guarded focus. No focus retry,
rollback, global event daemon or persistent project/session registry is added.
Uncertain native publication still requires inspection, never automatic replay.

## Installation and tests

Apply the hook and helper together with `python3 runtime/install_desktop.py --apply --movement-only`. The [coordinator](R8-deployment.md) preserves Quickshell history in this mode. `runtime/tests/test_close_event.py`, run through `bash runtime/check.sh`, checks settlement, lock availability, timeout and stale events using private state and fake native tools.
