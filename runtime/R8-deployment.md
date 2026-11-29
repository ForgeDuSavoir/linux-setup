# Desktop deployment and recovery

## One desktop coordinator

`runtime/install_desktop.py` is the only publication coordinator for controller,
desktop adapter, startup, pure admin and dependent Lua/QML. Python is installer
infrastructure, never an implementation fallback inside these native commands.

- Exact Rust 1.96.1, locked/offline desktop-only build; verify four ELF versions and
  pure admin v1 capabilities/core3/state3/marker1 before publication.
- Stage immutable-by-convention, hash-verified generations under
  `~/.local/libexec/agora-desktop/generations/<content-hash>/`, containing all four
  core desktop binaries and matching config templates. Stage has no active pointer, runtime
  metadata, core/compositor call or watched QML write.
- Public `~/.local/bin/{workspace-controller,session-desktop,session-startup,
  agora-desktop-admin}` become exact managed links through a single `current`
  pointer. Subsequent native upgrades switch the four-binary generation with one
  atomic pointer replacement, never overwrite an ELF with Python.
- First handoff from Python still involves multiple filesystem entries: stop only
  the positively identified matching Quickshell after explicit approval, hold the
  existing workspace flock, save evidence/backups/journal, defer the current login
  with the **pure admin subprocess** and publish compatible links/config.
  There is **no global filesystem transaction**. No public startup initialization,
  native focus/move/close, session lifecycle operation or inferred rollback runs.
- Validate existing v3 metadata without rewriting any byte; reject v2/corrupt
  input rather than silently migrate. Admin handles marker proposals without
  lock acquisition or IO: same-login valid phases/extras remain exact, failed
  attempts never get replayed. A new deferred marker prevents same-login reset.
- Live full handoff touches only critical Hyprland hooks/bindings/startup/scratchpad
  plus the versioned seven QML/JS files. Existing monitor/input/visual configuration
  and unknown personal extras are not overwritten. Explicit offline provisioning
  installs the base templates too.
- Snapshot native client/workspace assignments, focused monitors, core list and
  exact metadata before/after under the lock. A mismatch reports uncertainty,
  never repairs/adopts/moves windows. Private backups contain real evidence only
  outside Git. Core daemon/service/unit and project/profile/statistics files are
  outside this coordinator's write set.

### Consent, modes and installer routes

```sh
python3 runtime/install_desktop.py                       # no-effect plan
python3 runtime/install_desktop.py --stage               # prepare only, no activation
python3 runtime/install_desktop.py --preflight --allow-notification-history-reset
# Only after explicit agreement about the current RAM history:
python3 runtime/install_desktop.py --apply --allow-notification-history-reset
# Future native-only updates, never QML/history writes:
python3 runtime/install_desktop.py --apply --movement-only
python3 runtime/install_desktop.py --apply --startup-only
```

Staging or requesting a reduced update does not authorize Quickshell restart. Reduced modes require an existing compatible native deployment. Movement and startup modes can update the native cohort without changing QML; `--visuals-only` and `--inputs-only` target Hyprland configuration. Full no-op repeats
do not stop a shell or rewrite markers. Known shell matching uses `list --all`,
exact config path, UID and /proc executable identity; no broad process kill.

`--apply --offline` is explicit provisioning only: no known login signature,
no compositor instances and no Quickshell instances/ambiguous listing. It never
starts/reloads a compositor/bar or initializes a login. Ordinary live callers must
not use it to evade consent.

Legacy installer paths delegate to the coordinator:

- `configs/hypr/install_workspace_navigation.py` (plan default);
- `configs/session-manager/install_session_startup.py` (native startup-only unless
  full approval/offline is explicitly requested);
- desktop integration, Quickshell config and Hyprland config shell installers.
  Their old no-argument apply entry remains gated; explicit shell flags or
  `AGORA_ALLOW_NOTIFICATION_HISTORY_RESET=1` / `AGORA_DESKTOP_OFFLINE=1` propagate
  operator choices. Hyprland layout setup runs only after consent preflight.
- `configure_session_manager.sh` preflights before writing when desktop install is
  requested. `SESSION_MANAGER_INSTALL_DESKTOP=0` leaves all existing desktop
  helpers/config alone, not secretly downgrade a native helper.
- QML calls the native workspace-controller argv directly; Lua calls the quoted
  public command. No production installer imports a Python runtime implementation
  or copies the old `.py` over a native entry.

The historical source Python files and eight frozen R0 assets remain unchanged
for legacy/oracle tests. They are not a second production implementation.
An old installed controller file can remain unreferenced for historical/manual
recovery; native callers never execute it. Deleting such personal files is not
necessary for the switch and is not done implicitly.

## Journal, partial failure and explicit restore

Private `$XDG_STATE_HOME/linux-setup/desktop-cohort/<timestamp>/manifest.json`
records all before/after targets, generation pointers, modes, phase and prior
known-shell presence. Source bytes/marker/core/native evidence are privately backed
up before any publication. Prepared, shell-stopped, pointer/files-published,
verified and complete phases are not a promise of an all-or-nothing commit.

On failure stop and inspect. Do not automatically restart a possibly incompatible
bar, normalize state, roll back window/session actions or replay startup.
Restore is a separate operator action:

```sh
python3 runtime/install_desktop.py --restore /absolute/private/backup \
  --allow-notification-history-reset
```

Restore validates ownership, safe paths, generation/file hashes and the exact
managed target set. Every current target must be recorded before/after state;
foreign later edits or a later active generation refuse. Interrupted partial
publication is supported, including failure after stopping the bar but before
any pointer/file change. Previously running bar presence is remembered for explicit
recovery; a completed repeat restore is a no-op. Reduced restores never call
Quickshell. Config restoration occurs under the common lock, with only config
reload afterward as needed. **Logical state is never rolled back**; retain/defer
the current-login marker rather than restore an absent marker and permit a reset.

R4/R5 now also support `--restore ABSOLUTE_BACKUP`, with private manifests,
hash/mode checks, absent-target recovery and refusal of later foreign changes.
Their older pre-R8 backups have no manifest: use the additional
`--expected-current-sha256 EXACT_REVIEWED_INSTALLED_HASH` explicitly, otherwise
refuse. No legacy hash is guessed or backup history rewritten. R6/R7 already have
guarded single-lot restore; R7 runtime project/WAV recovery is separate from
helper-installer rollback and is never automated.

## Compatible command expansion

The later [session-files](session-files.md) feature adds a fifth managed command.
The original four remain the minimum generation ABI; target plans derive available
commands from each generation, so original manifests still restore correctly.
Expansion adds only a missing new command, never replaces a personal command;
rollback removes the added entry and restores the previous binding/generation.

## Test the coordinator

`bash runtime/check.sh` covers stage-only and offline provisioning, consent refusal, first handoff, no-op apply, reduced updates, partial failures, and explicit restore. The tests use private HOME/XDG state, fake desktop tools, and a private core where needed. They do not reset a live login or restart the user's shell.
