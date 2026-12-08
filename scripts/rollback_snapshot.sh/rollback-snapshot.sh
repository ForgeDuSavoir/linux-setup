#!/usr/bin/env bash

set -euo pipefail

usage() {
    printf '%s\n' 'Usage: rollback-snapshot [--check ID | --verify ID]' \
        '  No arguments  List Snapper root snapshots and show the current mount.' \
        '  --check ID    Check a recovery point from the normal @ boot.' \
        '  --verify ID   Check that @ was restored from that snapshot.' \
        'This command never restores, deletes or reboots. Use Btrfs Assistant to restore.'
}

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

subvol_field() {
    LC_ALL=C awk -F '[[:space:]]*:[[:space:]]*' -v key="$2" \
        '{ sub(/^[[:space:]]*/, "", $1); if ($1 == key) { print $2; exit } }' <<< "$1"
}

case "${1:-}" in
    '') [[ $# == 0 ]] || { usage >&2; exit 2; } ;;
    -h|--help) [[ $# == 1 ]] || { usage >&2; exit 2; }; usage; exit 0 ;;
    --check|--verify)
        if [[ $# != 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
            usage >&2
            exit 2
        fi
        ;;
    *) usage >&2; exit 2 ;;
esac

mount_info="$(findmnt -nro FSTYPE,FSROOT,VFS-OPTIONS -T /)" || fail 'Cannot identify the root mount.'
printf 'Current root (filesystem, path, options): %s\n' "$mount_info"
if [[ $# == 0 ]]; then
    sudo snapper -c root list || fail 'Cannot list Snapper snapshots from this boot. Use the normal @ boot if available.'
    exit 0
fi

mode="$1" id="$2"
read -r fs_type fs_root mount_opts <<< "$mount_info"
[[ "$fs_type" == btrfs && "$fs_root" == /@ && ",${mount_opts}," == *,rw,* ]] ||
    fail 'Run this check from the normal Btrfs @ boot, mounted read-write, not from a snapshot or live ISO.'

snapshot_path="/.snapshots/$id/snapshot"
numbers="$(sudo snapper --csvout -c root list --columns number)" || fail 'Cannot query Snapper config root.'
grep -Exq "${id}|\"${id}\"" <<< "$numbers" || fail "Snapper root snapshot #$id does not exist."
snapshot_info="$(sudo btrfs subvolume show "$snapshot_path")" || fail "Not a readable Btrfs subvolume: $snapshot_path"
snapshot_uuid="$(subvol_field "$snapshot_info" UUID)"
[[ "$snapshot_uuid" =~ ^[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}$ ]] || fail 'Cannot read the snapshot UUID.'
readonly_flag="$(sudo btrfs property get -ts "$snapshot_path" ro)" || fail 'Cannot read the snapshot read-only flag.'
[[ "$readonly_flag" == ro=true ]] || fail "Snapshot #$id is not read-only."
sudo test -d "$snapshot_path/var/lib/pacman/local" || fail "Snapshot #$id lacks a local Pacman database."
printf 'Snapper snapshot #%s: %s (UUID %s)\n' "$id" "$snapshot_path" "$snapshot_uuid"

for path in /.snapshots /var/lib/portables /var/lib/machines; do
    [[ "$(findmnt -nro TARGET -T "$path")" == / ]] || fail "$path is not inside the @ mount."
    info="$(sudo btrfs subvolume show "$path")" || fail "Missing nested Btrfs subvolume: $path"
    subvol_id="$(subvol_field "$info" 'Subvolume ID')"
    [[ "$subvol_id" =~ ^[1-9][0-9]*$ ]] || fail "Cannot read the subvolume ID of $path."
    printf 'Nested subvolume: %s (ID %s)\n' "$path" "$subvol_id"
done
for path in /boot /var/lib/pacman; do
    sudo test -d "$path" && [[ "$(findmnt -nro TARGET -T "$path")" == / ]] || fail "$path must be inside @."
done
[[ "$(findmnt -nro FSTYPE -M /boot/efi)" == vfat ]] || fail 'Expected a separate EFI partition mounted at /boot/efi.'

if [[ "$mode" == --check ]]; then
    command -v btrfs-assistant >/dev/null || fail 'Btrfs Assistant is not installed.'
    sudo grep -Eq '^[[:space:]]*configfile[[:space:]].*/grub-btrfs\.cfg"?[[:space:]]*$' /boot/grub/grub.cfg ||
        fail 'The main GRUB config does not load the snapshot menu.'
    sudo grep -Eq "^[[:space:]]*linux(efi)?[[:space:]].*[=,]subvol=\"?/?@/[.]snapshots/${id}/snapshot(\"|,|[[:space:]]|$)" /boot/grub/grub-btrfs.cfg ||
        fail "No GRUB boot entry targets snapshot #$id. Do not select a different snapshot by mistake."
    printf '\nGRUB lists snapshot #%s. This does not test boot.\n' "$id"
    printf '%s\n' 'Boot this snapshot in GRUB, then open Btrfs Assistant → Snapper → Browse/Restore.' \
        "Confirm that the selected snapshot is #$id and the restore target is @." \
        'Restore replaces @ only. Separate mounts (including /home and /boot/efi) are not rolled back.' \
        'If Btrfs Assistant reports an error, do not reboot blindly. Keep the old @ and follow the recovery guide.' \
        "After rebooting into the normal GRUB entry, run: rollback-snapshot --verify $id"
    exit 0
fi

root_info="$(sudo btrfs subvolume show /)" || fail 'Cannot inspect the current @ subvolume.'
[[ "$(subvol_field "$root_info" 'Parent UUID')" == "$snapshot_uuid" ]] ||
    fail "The current @ is not a direct Btrfs snapshot of #$id."
kernel="$(uname -r)"
sudo test -d "/usr/lib/modules/$kernel" || fail "No modules for the running kernel ($kernel)."
packages="$(pacman -Qq)" || fail 'Pacman cannot read the local package database.'
[[ -n "$packages" ]] || fail 'The local package database is empty.'
printf '\nVerified: writable @ was restored from #%s; kernel modules and the Pacman database are present.\n' "$id"
