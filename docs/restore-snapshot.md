# Restore a CachyOS system snapshot (Btrfs + GRUB)

`rollback-snapshot` is a diagnostic tool. It does not modify subvolumes, change the bootloader, or reboot. Snapper's own `rollback` command is not appropriate here: GRUB and `fstab` explicitly mount `@`, ignoring the Btrfs default subvolume. The actual restore uses [CachyOS's GRUB procedure with Btrfs Assistant](https://wiki.cachyos.org/configuration/btrfs_snapshots/#restoring-from-a-snapshot).

## Choose a recovery point

1. Have an external backup of important data and the EFI partition, and a live USB. Do not start a package update during recovery. The root snapshot restores system files, `/boot` except the EFI partition, and `/var/lib/pacman` together. It does not restore `/home`, `/root`, `/srv`, `/var/{cache,log,tmp}`, or `/boot/efi`.
2. From the normal system, run `rollback-snapshot` to list snapshots, then `rollback-snapshot --check ID` with the ID from the `safe-update` log or Snapper. Save the selected UUID and the IDs printed for `/.snapshots`, `/var/lib/portables` and `/var/lib/machines` so they can be compared afterward. The check confirms the menu entry exists, not that it boots. If the menu is stale and normal `@` still works, regenerate GRUB with `sudo grub-mkconfig -o /boot/grub/grub.cfg` and run the check again.

## Boot the snapshot from GRUB

Reboot and select **that exact snapshot and one of its kernels** in the GRUB snapshot submenu. This is a temporary boot, not a restoration. If normal `@` cannot boot, skip the preflight command and identify the correct snapshot from GRUB and the saved update log. If the snapshot cannot boot either, use the live USB; use Btrfs Assistant from the live environment if available. Do not switch a source snapshot to read-write just to boot it.

## Restore and verify

1. Open **Btrfs Assistant → Snapper → Browse/Restore**. Select the same snapshot number and confirm the restore target is **`@` on the correct filesystem**. If the target cannot be confirmed, cancel. Use Btrfs Assistant 3.1.0 or a version tested on this layout.
2. On this version, the assistant keeps the previous root as `@_backup_…`, creates a writable copy at `@`, and moves nested subvolumes into the replacement. **If migration is reported as failed, do not reboot blindly or repeat the restore.** The operation can be partial. From the current session or live USB, inspect the Btrfs filesystem mounted read-only with `subvolid=5`: locate both root trees and check where `/.snapshots`, `/var/lib/portables` and `/var/lib/machines` ended up before attempting a repair. Keep both trees and the ESP intact. The saved root alone is not a second copy of the nested subvolumes.
3. After a successful restore, boot the **normal** GRUB entry and run `rollback-snapshot --verify ID`. This checks that the writable `@` is a direct snapshot of the selected UUID, that the nested subvolumes and Snapper listing are available, and that the running kernel has a modules directory and Pacman can read a nonempty local database. Compare the nested subvolume IDs with the preflight output. These checks are not a full package integrity audit or an EFI restore.
4. Test normal use, including `npm -v` and `pi --version` without sudo. Keep the saved root until the workstation has been validated. Neither script deletes it.

## Install or test the wrapper

From the repository root:

```sh
bash scripts/rollback_snapshot.sh/test-rollback-snapshot.sh
bash scripts/rollback_snapshot.sh/install_rollback-snapshot.sh
```

The tests mock privileged commands and do not touch the actual filesystem or GRUB. Test the complete recovery in a VM with the same nested subvolumes and separate EFI mount before relying on it on this workstation.
