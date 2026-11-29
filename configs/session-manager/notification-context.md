# Session notifications

Popups appear at the top left of each screen. The history button is the first item in the bar; it opens an all-context history aligned below the button. Background session attention is shown on the corresponding session in the bar.

## Ownership and compatibility

Session Manager owns logical session identities, lifecycle and order. Quickshell handles notification presentation: `SessionService.qml` supplies confirmed desktop context, `NotificationStore.qml` hosts the single notification server and history, and `NotificationService.qml` renders popups. Untagged notifications, including Beeper notifications without a context hint, remain global.

## Standard notification hint

Send an optional string hint `x-agora-context` in the standard `org.freedesktop.Notifications.Notify` hints map:

| Value | Meaning |
| --- | --- |
| `session:<UUID>` | Specific session; canonical lowercase hyphenated UUID |
| `neutral` | Neutral desktop, not a session UUID |
| `global` | Show independently of selected session |
| Missing/invalid | Recorded as `unknown`, presented globally; never guess active session |

Example with an **explicitly selected test UUID**, not a production auto-capture wrapper:

```sh
notify-send --hint=string:x-agora-context:session:11111111-1111-1111-1111-111111111111 'Synthetic test' 'No private content'
```

The caller of an asynchronous operation must capture its UUID when work starts and retain that value until notification emission. Setting an environment variable without transmitting the hint does nothing. Hints are same-user coordination, not authentication/security isolation. No correlation by app name, summary or notification arrival's active session is implemented.

A well-formed UUID absent from a fresh session list is marked orphaned and presented globally. Its original context/source remain in history; it never creates a session. If the session list is stale, retain scoped attribution conservatively rather than guessing that the session stopped. On a subsequent fresh list, orphan status is reconciled. A live notification newly orphaned can be surfaced globally once.

## Emission helper and script inventory

The session configuration installer provides [`agora-notify`](../../runtime/R4-notify.md). It reads confirmed context through `session-desktop status` and sends notifications through `notify-send`; it does not require Quickshell IPC or modify core state.

```sh
# Freeze once, before launching the asynchronous work. Inherited snapshots
# are validated and preserved, so child jobs retain their parent's origin.
AGORA_NOTIFICATION_CONTEXT="$(agora-notify capture)" || AGORA_NOTIFICATION_CONTEXT=global
export AGORA_NOTIFICATION_CONTEXT
# ... work, potentially while the user changes sessions ...
agora-notify send 'Processing finished' 'Synthetic example'

# Explicit modes do not look up whatever session happens to be current now.
agora-notify send --context "session:<canonical-UUID>" 'Finished' 'Details'
agora-notify send --global -u critical 'System operation failed' 'Details'
```

`capture` prints a validated inherited `AGORA_NOTIFICATION_CONTEXT`, or captures
the confirmed displayed session/neutral context. Missing/inconsistent desktop
state fails (it never invents neutral). The script examples deliberately choose
global on that failure, without blocking their main operation. `send` **never**
recaptures: explicit `--context`/`--global` wins, otherwise it uses the inherited
value, otherwise global. Invalid explicit/inherited values are rejected.
Options include urgency, app name, expiration and replacement ID; summary/body
are literal subprocess arguments, never shell-evaluated.

Inventory of actual repository emitters and installed scripts:

| Emitter | Context policy and capture point |
| --- | --- |
| `scripts/pre-edit/pre-edit.sh` | Capture at processing start, before auto-editor; preserve an inherited recording snapshot. Completion/failure notifications and child operations share it. |
| `configs/obs/scripts-lua/obs-post-record{,-gaming}.lua` | Capture on `OBS_FRONTEND_EVENT_RECORDING_STARTED`, with a two-second time budget; pass that immutable value to the background stop hook. Missing start event/reload during recording uses global, never the stop-time session. |
| `configs/obs/scripts-sh/obs-post-record{,-gaming}.sh` | Accept the recording context as argument 2, export to pre-edit and use it for all notifications. No capture at recording stop. Without a supplied/inherited context, use global. |
| `scripts/safe-update/safe-update.sh` | System-wide operation; remains global through the existing untagged sender. No per-project ownership inferred. |
| `scripts/text-tools/{dictation-start,dictation-stop,text-insert}.sh` | Global desktop/input-tool status; remains untagged/global. Scoping an entire recording/transcription across separate invocations would require a separate policy/state change, not a stop-time guess. |
| `configs/kdenlive/scripts-sh/kdenlive-post-render.sh` | Existing completion-only hook lacks a render-start snapshot; remain global. Never capture the currently selected session at render completion. |
| `configs/pi/{photocraft,filmcraft}/launch_*_ai.sh` | Immediate launcher errors remain global. No FilmCraft render-completion integration is added. |
| [`transcribe-media`](../../scripts/transcribe-media/README.md) | Capture at job start and use that context for its completion notification. |
| Pi [`session-notifications`](../pi/session-notifications/README.md) extension | `session-pi` passes confirmed launch context as environment and literal terminal command arguments. Capture once at `agent_start` (preserving that inherited origin), retain across retries/continuations, emit at `agent_settled`, not `agent_end`. No late active-context lookup; explicit global fallback, abort/reload suppression, distinct generic error title. Existing Pi requires idle `/reload`; new processes auto-load. |
| Pi `ctx.ui.notify` calls | In-terminal UI messages, not desktop D-Bus notifications; unchanged and not the completion emitter. |

For OBS, `bash configs/obs/configure_obs.sh --scripts-only` updates the hooks without replacing profiles or scenes. System Lua files require administrator authorization. Reload the hooks in OBS between recordings; a reload during a recording loses its start snapshot. Missing capture falls back to global.

## State and presentation

The one history remains newest-first, at most 100 entries, in RAM only. Each entry retains native ID, local replacement key, timestamp, app name, summary, body and urgency, plus context, attribution source (`explicit`, `unattributed`, `invalid-hint`), orphan flag, `live`, `popup`, and `unread` flags. Context identity is captured at reception, never replaced by the currently selected session later.

- Current confirmed context: popup, no unread flag.
- Other session/neutral context: no popup, unread flag on its square border.
- Global/unknown/orphan: popup in any context, no session badge.
- Unconfirmed/stale graphical context: scoped popups are hidden by a presentation filter, without changing their stored popup/unread eligibility. No context is acknowledged and no outgoing foreground popup is marked unread until a different context is actually confirmed. A failed/cancelled switch can restore the already-visible popup without replaying a background backlog.
- Entering a confirmed context clears its unread flags without deleting history or replaying suppressed popups.
- Leaving a still-live foreground scoped popup hides it and retains attention for that context. Hiding does not call `dismiss()`/`expire()`.
- Expiry and client closure end the live popup but preserve unread history. History deletion/clear/100-entry eviction removes attention belonging only to removed entries and hides their popups, without forcibly closing application notifications.
- Replacing a live native ID updates one history entry, attribution, attention and timeout rather than duplicating it. Quickshell updates replacement properties rather than emitting its new-notification signal; their changes are coalesced in the store. **An entirely identical replacement emits no observable change on this Quickshell build and is treated idempotently:** it does not re-alert/re-mark an already acknowledged entry. No D-Bus traffic sniffer is added to bypass that limitation.

`SessionStrip.qml` checks each case's exact scoped context directly against retained unread entries, with a strict boolean and an explicit exclusion of the current context, and renders a red border independently from the current-session background. Global/unknown entries cannot feed a session badge, including a stale global unread flag; receiving global notifications must not clear genuine pending notifications of another session. The private-bus regression uses three sessions and verifies that global/untagged messages add no red borders while an existing B notification remains scoped only to B. The history view remains an all-context view and displays context and attention; its existing clear action is preserved, with an additional per-entry removal control. Opening history alone does not acknowledge every context or claim messages have been read in the originating application.

Compositor workspace/special-workspace events invalidate desktop confirmation and trigger a fresh shared snapshot. Periodic reads still cover external core changes; there is a bounded observation delay (normally up to two seconds). No scheme can atomically join an external core mutation, compositor transition and incoming D-Bus message. A pending/failed selection does not itself acknowledge a background context.

## Lifecycle and privacy

Per-notification lifetime timers are instantiated independently of popup visibility and screen count. Suppressed notifications therefore still expire and are not retained indefinitely as live objects to implement history. Preserve the existing 5-second default (10 seconds for critical), hover pause, actions, and close button. Positive sender timeout and continuous hover are bounded to five minutes; timers restart for observable replacements. Urgency does not override session scoping. Notification content is not written to disk. As before, Quickshell reload resets history and attention; core sessions/order persist.

## Validation and deployment

- `python3 configs/session-manager/test-agora-notify.py`: capture and emission with fake tools and temporary media, including an origin change during an asynchronous job.
- `node configs/session-manager/test-notification-policy.js`: attribution matrix, foreground/background, neutral/global/unknown, orphan transitions, failed/unconfirmed switches, replacement, expiration, eviction, deletion and no replay.
- `python3 configs/session-manager/test-notification-store.py`: actual Quickshell server and actual `Notify`, replacement, expiry and `CloseNotification` calls on a **private D-Bus**, offscreen; fake session state and synthetic payloads. Tests actual red case borders and clearing without opening a real desktop window. It never connects to the user's notification bus or reads personal content.
- Existing session-service/menu/controller tests and Qt 6 QML lint remain required. Wayland popup rendering is a separate visual acceptance check; the offscreen test exercises the store and strip, not a PanelWindow.

The targeted installer copies policy/store/service together with the shell and session components. Changing watched files normally reloads Quickshell and resets in-memory history: obtain approval before live installation. Do not test live session switching/window moves as an implicit part of deployment.
