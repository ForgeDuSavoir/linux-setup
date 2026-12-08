# Safe update (Arch/CachyOS)

## Run an update

From a terminal, run as your regular user:

```sh
safe-update
```

It requests sudo for privileged operations. This wrapper expects a writable Btrfs root at `@`, Snapper config `root` with snapshots under `@/.snapshots`, and GRUB with grub-btrfs under `/boot/grub`.

## What happens before the update

Before updating packages, it creates a read-only Snapper point and logs its ID, runs `grub-mkconfig`, then checks that the main GRUB config loads the snapshot menu and that a kernel entry targets that exact snapshot. It does not reinstall GRUB or verify that the entry boots. If any of these checks fail, no update starts; a snapshot already created is kept under its normal retention policy.

The snapshot uses Snapper's `number` cleanup with `important=yes` (`source=safe-update`). The existing `NUMBER_LIMIT_IMPORTANT=5` keeps the five most recent important snapshots, counted separately from ordinary `snap-pac` snapshots; any other snapshots marked important share that quota. Existing snapshots are not reclassified or manually deleted. A root snapshot is not an external backup and does not include `/home` or `/boot/efi`.

## Update stages and results

The script keeps the system update separate from Topgrade's other steps:

1. Upgrade the system with `paru --pacman pacman -Syu --noconfirm` when Paru is installed (including its usual AUR behavior); otherwise use `sudo pacman -Syu --noconfirm`.
2. Run `topgrade --disable system`. This still runs after a system failure and keeps Topgrade's configuration for secondary steps. A successful secondary pass does not override a failed system pass.
3. Sync the ArtCraft release archive and install the Arch packages only after the system pass succeeds. Sync failure stops installation. Secondary Topgrade failure alone does not stop ArtCraft. Existing Pacman signature and trust checks still apply.

The terminal and log show a final status by stage. A failed stage sets a nonzero exit status, even if other stages succeed. No automatic rollback is performed. See the [rollback guide](restore-snapshot.md) to use a recovery point. The private per-user lock lives under `$XDG_RUNTIME_DIR`; private logs are under `${XDG_STATE_HOME:-$HOME/.local/state}/linux-setup/logs`. Update processes run with umask `022` regardless of the caller's umask. Do not run a separate package updater at the same time.

## Install or test the wrapper

Run the isolated integration checks with `bash scripts/safe-update/test-safe-update-artcraft.sh` from the repository root. They do not use real sudo, GRUB, package managers, notifications or the release archive. Install only the wrapper with `bash scripts/safe-update/install_safe-update.sh`.
