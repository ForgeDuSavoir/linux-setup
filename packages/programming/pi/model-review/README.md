# Review and adopt GPT models in Pi

Run `/skill:pi-model-review` when you want to review a release. The skill compares published prices and performance with the models selected in existing conversations, then proposes replacements by exact provider/model and a separate default for new conversations. It does not check releases in the background. Its inventory reads local v3 session metadata and reports counts, not messages or conversation names. Pass the actual session root, including custom storage if used.

The skill supplies the exact commands after you approve the proposals. Apply a replacement from an interactive terminal with Pi closed; the process scan is advisory, not a lock. A confirmation is required to continue past a warning. If the command inherits a persistent Pi session identity, it skips that session. Change it through Pi itself or close it and run the command externally. An unavailable target, earlier session format, or an uncertain update is never silently treated as success.

For closed v3 sessions, Pi appends the replacement to the active branch. It leaves prior messages and other branches intact. Per-file backups and a private journal are stored under `${XDG_STATE_HOME:-$HOME/.local/state}/linux-setup/pi-model-review/`. In the journal, `prepared` records the source path and its backup before Pi attempts an append; `updated` means the append was verified. After an interruption, compare the file with the backed-up bytes and the journal with Pi closed. Do not overwrite a session that has gained new messages. No rollback or retry is automatic. Changes to the global default are separate and do not override project defaults.

The Pi installer deploys the skill. To install it alone, from the repository root:

```sh
python3 packages/programming/pi/model-review/install.py --apply
```

Use `/reload` in existing Pi instances to discover the new files. The `test-*.mjs` scripts exercise the workflow with temporary fixtures and the installed Arch Pi SessionManager module; no real instance, conversation or provider request is needed.
