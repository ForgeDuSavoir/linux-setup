#!/usr/bin/env bash

set -euo pipefail

# Use the per-user runtime directory so separate users and private tests do not
# share a predictable file in /tmp. Keep the lock inode after the run.
LOCK_FILE="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is required}/safe-update.lock"
original_umask="$(umask)"
umask 077
exec 200>"$LOCK_FILE"
umask "$original_umask"

if ! flock -n 200; then
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u normal "Safe update" "An update is already running." || true
    fi

    echo "✗ Another safe-update instance is already running."
    exit 1
fi

SNAPPER_CONFIG=root
SNAPSHOT_DESC="Before system update $(date '+%Y-%m-%d %H:%M:%S')"
GRUB_DIR=/boot/grub
LOG_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/linux-setup/logs"
LOG_FILE="$(
    umask 077
    mkdir -p "$LOG_DIR" &&
        mktemp "${LOG_DIR}/safe-update-$(date '+%Y%m%d-%H%M%S')-XXXXXXXX.log"
)"

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send "$1" "$2" || true
    fi
}

stop_sudo_keepalive() {
    kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    wait "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
}

echo "==> Safe system update"
echo "Log: $LOG_FILE"

echo "==> Requesting sudo access..."
sudo -v
echo "✓ Sudo access granted."

while sudo -n -v; do
    sleep 60
done 200>&- 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap stop_sudo_keepalive EXIT

upgrade_system() {
    # Keep the Arch/AUR route formerly used by Topgrade. Observe the package
    # manager exit status directly, not Topgrade's aggregate or translated output.
    if command -v paru >/dev/null 2>&1; then
        paru --pacman pacman -Syu --noconfirm
    else
        sudo pacman -Syu --noconfirm
    fi
}

prepare_snapshot_boot_entry() {
    local id="$1"
    sudo grub-mkconfig -o "$GRUB_DIR/grub.cfg" || return
    if ! sudo grep -Eq '^[[:space:]]*configfile[[:space:]].*/grub-btrfs\.cfg"?[[:space:]]*$' "$GRUB_DIR/grub.cfg"; then
        echo '✗ The main GRUB config does not load the grub-btrfs snapshot menu.'
        return 1
    fi
    if ! sudo grep -Eq "^[[:space:]]*linux(efi)?[[:space:]].*[=,]subvol=\"?/?@/[.]snapshots/${id}/snapshot(\"|,|[[:space:]]|$)" "$GRUB_DIR/grub-btrfs.cfg"; then
        echo "✗ No GRUB boot entry targets Snapper snapshot #$id."
        return 1
    fi
}

run_update() {
    # Package managers and their children must not inherit the caller's umask.
    umask 022
    local failed=0 status snapshot_id='' fs_type fs_root mount_opts
    local snapshot grub='Skipped — no verified snapshot'
    local system secondary artcraft_sync artcraft_install
    local snapshot_list='Skipped — no verified snapshot'

    if ! read -r fs_type fs_root mount_opts < <(findmnt -nro FSTYPE,FSROOT,VFS-OPTIONS -T /) ||
        [[ "$fs_type" != btrfs || "$fs_root" != /@ || ",${mount_opts}," != *,rw,* ]]; then
        snapshot='FAILED — expected Btrfs @ mounted read-write; no updates started'
        failed=1
    else
        echo '==> Creating Btrfs snapshot...'
        notify 'Safe update' 'Creating Btrfs snapshot...'
        if snapshot_id="$(sudo snapper -c "$SNAPPER_CONFIG" create --type single --print-number \
            --cleanup-algorithm number --userdata 'important=yes,source=safe-update' \
            --description "$SNAPSHOT_DESC")"; then
            if [[ "$snapshot_id" =~ ^[1-9][0-9]*$ ]]; then
                snapshot="OK (#$snapshot_id)"
                echo "==> Refreshing GRUB for Snapper snapshot #$snapshot_id..."
                if prepare_snapshot_boot_entry "$snapshot_id"; then
                    grub="OK (#$snapshot_id)"
                else
                    grub="FAILED — snapshot #$snapshot_id retained; no updates started"
                    failed=1
                fi
            else
                snapshot='FAILED — Snapper returned an invalid ID; no updates started'
                failed=1
            fi
        else
            status=$?
            snapshot="FAILED (exit $status); no updates started"
            failed=1
        fi
    fi

    if (( failed )); then
        system='Skipped — recovery point not verified'
        secondary="$system"
        artcraft_sync="$system"
        artcraft_install="$system"
    else
        notify 'Safe update' "Snapshot #$snapshot_id listed in GRUB. Starting updates..."
        echo '==> Updating system packages...'
        if upgrade_system; then
            system='OK'
        else
            status=$?
            system="FAILED (exit $status)"
            failed=1
        fi

        echo '==> Running secondary Topgrade updates (system excluded)...'
        if topgrade --disable system; then
            secondary='OK'
        else
            status=$?
            secondary="FAILED (exit $status; see Topgrade summary above)"
            failed=1
        fi

        if [[ "$system" != OK ]]; then
            artcraft_sync='Skipped — system update failed'
            artcraft_install='Skipped — system update failed'
        elif ! command -v sync-artcraft-releases >/dev/null 2>&1 || ! command -v install-artcraft-releases >/dev/null 2>&1; then
            artcraft_sync='Skipped — missing ArtCraft helper'
            artcraft_install='FAILED — missing ArtCraft helper'
            failed=1
        else
            echo '==> Synchronizing ArtCraft releases...'
            if sync-artcraft-releases; then
                artcraft_sync='OK'
                echo '==> Installing ArtCraft Arch packages...'
                if install-artcraft-releases; then
                    artcraft_install='OK — installed or already current'
                else
                    status=$?
                    artcraft_install="FAILED (exit $status)"
                    failed=1
                fi
            else
                status=$?
                artcraft_sync="FAILED (exit $status)"
                artcraft_install='Skipped — release synchronization failed'
                failed=1
            fi
        fi
    fi

    if [[ -f /var/run/reboot-required ]]; then
        echo
        echo "⚠ Reboot is recommended."
    else
        echo
        echo "✓ No reboot-required file found."
    fi

    if [[ "$snapshot" == 'OK ('* ]]; then
        echo
        echo 'Available snapshots:'
        if sudo snapper -c "$SNAPPER_CONFIG" list; then
            snapshot_list='OK'
        else
            status=$?
            snapshot_list="FAILED (exit $status)"
            failed=1
        fi
    fi

    printf '\n==> Safe update summary\n'
    printf '%-24s %s\n' 'Snapshot:' "$snapshot" 'GRUB snapshot entry:' "$grub" 'System:' "$system" \
        'Topgrade (secondary):' "$secondary" 'ArtCraft sync:' "$artcraft_sync" \
        'ArtCraft installation:' "$artcraft_install" 'Snapshot list:' "$snapshot_list"
    return "$failed"
}

update_status=0
run_update 2>&1 | tee "$LOG_FILE" || update_status=1
if (( update_status )); then
    notify 'Safe update failed' "Check the summary and log: $LOG_FILE"
else
    notify 'Safe update completed' "See the summary in $LOG_FILE."
fi

echo
read -r -p "Press Enter to close..." || true
exit "$update_status"
