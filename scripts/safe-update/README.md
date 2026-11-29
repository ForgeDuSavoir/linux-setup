# Safe update (Arch/CachyOS)

Run `safe-update` as your regular user in a terminal. It requests sudo for privileged operations and creates a Snapper snapshot before making changes. It keeps the system update separate from Topgrade's other steps:

1. Upgrade the system with `paru --pacman pacman -Syu --noconfirm` when Paru is installed (including its usual AUR behavior); otherwise use `sudo pacman -Syu --noconfirm`.
2. Run `topgrade --disable system`. This still runs after a system failure and keeps Topgrade's configuration for secondary steps. A successful secondary pass does not override a failed system pass.
3. Sync the ArtCraft release archive and install the Arch packages only after the system pass succeeds. Sync failure stops installation. Secondary Topgrade failure alone does not stop ArtCraft. Existing Pacman signature and trust checks still apply.

The terminal and log show a final status by stage. A failed stage sets a nonzero exit status, even if other stages succeed. Snapshot failure prevents all updates. No automatic rollback is performed. The per-user lock lives under `$XDG_RUNTIME_DIR`; logs are under `${XDG_STATE_HOME:-$HOME/.local/state}/linux-setup/logs`. Do not run a separate package updater at the same time.

Run the isolated integration checks with `bash scripts/safe-update/test-safe-update-artcraft.sh` from the repository root. They do not use real sudo, package managers, notifications or the release archive. Install only the wrapper with `bash scripts/safe-update/install_safe-update.sh`.
