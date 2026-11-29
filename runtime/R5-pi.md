# Session-aware Pi launcher

## Conversation selection

Session-aware launches now append the native Pi `--continue` option. Pi selects
its most recent saved conversation for the routed working directory, or starts
a new conversation if none exists. Project/Neutral/unowned/explicit-Agora routing,
notification origin, terminal environment and failure policies are unchanged.
Plain manual `pi` commands are not globally modified; `/new` remains available.

Storage/selection is owned by Pi (including its existing storage overrides), not
a new project registry or a parser of personal transcripts. Grouping is by project
path, not logical session UUID; Neutral and no-session launches share Agora's
conversation group. Renamed paths and simultaneous opens of the same conversation
are not solved here; no automatic focus, instance lock or transcript migration.

## Contract

The public command remains `~/.local/bin/session-pi [--agora]`.

- Default: query the public v3 `session-manager --json session list`. Active
  project routes through `--json project list` to that project's current path.
  Active Neutral UUID and no-active session route to explicitly configured
  `agora_root`. They remain different notification origins.
- `--agora` explicitly selects Agora without querying the routing catalogue. Its
  fresh capture may still describe the originating session; cwd is not identity.
- Configuration: `$XDG_CONFIG_HOME/agora-workflow/config.toml`, otherwise
  `$HOME/.config/agora-workflow/config.toml`. Empty XDG uses the default; relative
  XDG fails when config is needed. Read full TOML with pinned native
  `toml = 0.8.23` (parse-only, already probed in R0). No Python parser subprocess.
  Other settings are preserved/ignored, not rewritten.
- Missing/bad config, unavailable daemon/project, invalid v3 replies, relative/
  missing/non-directory/final-symlink cwd fail with exit 1; no invented root,
  Yazi/AGENTS discovery, model selection, stats or core mutation. Project routing
  does not need Agora config. Neutral does not query an unavailable project source.
- Session/project queries retain 35 s per request, literal argv and no retries.
  Reuse R2's bounded direct-child transport, 4 MiB per stdout/stderr stream.
- Remove inherited `AGORA_NOTIFICATION_CONTEXT` from the capture child's
  environment. Invoke absolute `~/.local/bin/agora-notify capture` once, with
  a 2 s deadline. Validate lowercase canonical UUID/global/neutral; require the
  routed UUID or unowned neutral exactly, except explicit `--agora` which accepts
  any valid fresh origin. Missing/failing/timed-out/malformed/UTF-8-invalid or
  inconsistent capture falls back to explicit `global`, never to a guessed UUID.
- Invoke absolute `~/.local/bin/launch-terminal-command DIR env
  AGORA_NOTIFICATION_CONTEXT=VALUE pi --continue`. Set the same environment variable and
  preserve other inherited environment values. No shell evaluation; spaces,
  Unicode, quotes and metacharacters remain literal. The argv prefix survives
  stale environments in reused terminal servers. Terminal stdio is inherited,
  waiting remains unbounded as before, and failure is never retried.

Routing is a snapshot, not a new transaction: an external context change between
routing and capture keeps the planned cwd but yields global on mismatch. Directory
validation does not pin a directory inode across an external terminal launch.
Capture timeout owns/kills/reaps only its direct child, not unrelated descendants.

### Explicit compatibility differences

Reuse typed R2 v3 session/source validation: missing active-id field, duplicate
identities, malformed inactive sessions/sources and malformed project rows fail
closed, rather than silently ignoring them as the older Pi-specific parser could.
Valid v3 replies preserve routing. Like the other new runtime commands, HOME must
be supplied; no passwd-database fallback. New read-only `--version` needs no HOME,
daemon or config. Invalid options still exit 1; diagnostics are useful but not
byte-for-byte Python exception text.

## Installation

```sh
python3 runtime/install_pi.py          # no-effect plan
python3 runtime/install_pi.py --apply  # launcher only, no model/terminal/reload
python3 runtime/install_pi.py --restore /absolute/private/backup
```

Pinned Rust 1.96.1, locked/offline build, ELF/version validation, private backup,
atomic replacement at mode 0755, unchanged reinstall no-op. Refuses symlink/
nonregular targets and unsafe backup ancestry. Uses the shared runtime builder
in `install_notify.py`; that installer's standalone apply still changes only
the notification helper. No toolchain installation or automatic rollback.

The session configuration installer uses the native launcher. The Pi notification installer can update an existing launcher and leaves a missing one absent. Restore rejects later foreign changes; older backups without a manifest require a reviewed `--expected-current-sha256`. New launches use the installed command; existing Pi instances are not restarted.

## Tests

`bash runtime/check.sh` verifies routing, continuation, stale terminal environments, notification fallback and installer recovery using a private core, a stub Pi executable and synthetic paths. It does not open a real conversation.
