# Notification helper

`agora-notify` captures a desktop context and sends standard desktop notifications. It does not own a server or history; see [notification context](../configs/session-manager/notification-context.md).

## Contract

`agora-notify capture` prints a validated inherited AGORA_NOTIFICATION_CONTEXT,
including explicit global/unowned, without HOME/backend access. Invalid inherited
values fail; they never trigger a fresh capture. Without inheritance, query the
existing absolute `~/.local/bin/session-desktop status`, with its original 35 s
budget, and require an actual boolean confirmed flag and consistent displayed/
active/member identity. A real Neutral instance uses session:UUID; legacy no-active
uses neutral. Unknown/unconfirmed/malformed state fails, never invents Neutral.

Capture uses the public `session-desktop` command rather than embedding desktop or core logic.

`send [--context VALUE | --global] [-u low|normal|critical] [-a NAME]
[-t INTEGER] [-r UINT32] SUMMARY [BODY]` retains defaults, short/long options,
long-option unique abbreviations, repeated same options, explicit `--`, optional
body, negative expiration and integer normalization. Context priority is explicit
global/context > inherited > global. Invalid values fail rather than recapturing.
Only canonical lowercase UUID context syntax is accepted. Syntax errors return 2,
operational/validation errors 1, success/help 0; `--version` is a new read-only path.
Help text/diagnostic wording is not byte-for-byte argparse output. CLI numeric
syntax is ASCII decimal (with signs/underscores as supported), not exotic Unicode
digit coercion. Negative/dash message arguments and literal quotes/shell syntax
are preserved without evaluation.

Emission calls `notify-send` through literal argv, including
`--hint string:x-agora-context:VALUE`, app name, urgency, optional expiration/
replacement, and `-- SUMMARY BODY`. Replacement ID is checked as u32; expiration
is kept as a normalized arbitrary-length signed decimal string, avoiding a new
helper-side i64 overflow restriction. The emission budget remains 10 s.
**Send never consults status** and is never retried after failed/uncertain emission.

Existing outer deadlines remain authoritative: Pi capture 2 s, Pi send 3 s,
OBS capture 2 s. R4 does not change the extension's settled hook, payload privacy,
abort/error/reload rules or the shared Quickshell attribution/attention policy.
The common direct-child transport adds the already reviewed 4 MiB per-stream
capture bound; oversized/invalid results fail without retry. Native sender output
is captured, not replayed into model context; routine notify-send emits no stdout.

## Installation and restore

```sh
python3 runtime/install_notify.py          # no-effect plan
python3 runtime/install_notify.py --apply  # pinned offline build, helper only
python3 runtime/install_notify.py --restore /absolute/private/backup
```

The installer builds only `agora-notify` with Rust 1.96.1, locked dependencies,
fixed runtime target directory and offline Cargo; verifies ELF/version without
status/send; privately backs up the previous command and atomically replaces
`~/.local/bin/agora-notify` at 0755. Refuses symlink/nonregular targets/unsafe backup
paths; repeated unchanged installation is a no-op. It never installs toolchains,
starts a service or emits a notification. Reverting to a saved prior helper is
an explicit operator action, not an automatic retry/rollback after uncertainty.

The session configuration and Pi notification installers use the same native build. Restore validates the manifest and refuses later foreign changes; older backups without a manifest require a reviewed `--expected-current-sha256`. See [recovery](R8-deployment.md). Install and restore send no notifications.

## Tests

`bash runtime/check.sh` covers capture and send with frozen compatibility fixtures, fake senders, an asynchronous context change and an offscreen Quickshell server on private D-Bus. No notification is sent to the live server.
