# SUPER+F1 — attention-first session navigation

## Selection policy

`SUPER+F1 → quickshell ipc call sessions nextAttention`.

Use exactly `SessionService.sessions`, the ordered array displayed by
SessionStrip, not alphabetical order or notification arrival order:
1. First row with `NotificationStore.hasUnread(row.id) === true`.
2. Otherwise successor of active session, wrapping to the first row.
3. No active session: first row. Zero rows or only the current row: no switch.

Neutral UUID sessions participate normally. Global, unknown, unowned-desktop
and orphan notifications do not create arbitrary session targets.

## Architecture and sequencing

The existing sessions IPC handler forwards to SessionService; shell.qml wires
the existing NotificationService as its notification state. No second store,
new daemon/project registry or core protocol change.

Service navigation phases:
- `idle`: accept a shortcut unless another action is running.
- `choose`: invalidate the old generation and request fresh desktop status;
  wait for an older read to finish if necessary, never use its obsolete reply.
  Refuse unconfirmed/unavailable state. Reconcile notification policy against
  the confirmed current context, then select one target.
- `confirm`: use the existing serialized `session-desktop switch UUID` path;
  remain busy through action exit **and** its immediately requested status read.
  A confirmed displayed UUID completes the request; no further automatic switch.

Additional shortcuts/manual actions are ignored while busy, not queued against
old unread flags. Existing two-second status polling remains; the shortcut and
post-action refresh do not wait for it. No timer, sleep or retry loop is added.
Qt.callLater only schedules the refresh on the event loop.

NotificationStore alone acknowledges actual confirmed visibility through its
existing policy. The shortcut never clears unread flags optimistically. Backend
failure or a successful hide-first action that did not reach the target does not
acknowledge that target or auto-replay the switch. Missing/unconfirmed snapshots
release busy with an error. Later normal status reads may naturally acknowledge
a context that is actually confirmed, including after an uncertain action reply.

Desktop switching continues to own workspace selection and existing safeguards;
no window adoption/movement policy is introduced. Attention is evaluated once
at selection time; new notifications do not continuously retarget an in-flight
switch. There is no atomic transaction across notification receipt, backend
actions and independent compositor changes.

## Tests

Run `bash runtime/check.sh` from the repository root. The attention tests exercise bar order, pending priority, wrap, busy state and acknowledgement using fake desktop state and a private offscreen notification service.

## Coordinated activation

```sh
python3 runtime/install_desktop.py --apply --allow-notification-history-reset
```

Use the full coordinated path, not movement-only or manual QML copies: F1 and
its IPC handler must be deployed together. The normal installer stages the same
assets. The coordinator provides private backups/journal and immediate logical/
desktop/state comparisons. Existing notification RAM is not persisted or exported
as a workaround. Explicit restore also requires the appropriate reload consent.

Use `quickshell ipc show` to inspect whether `sessions.nextAttention()` is exposed without invoking it.
