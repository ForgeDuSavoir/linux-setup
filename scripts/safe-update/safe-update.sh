#!/usr/bin/env bash

set -euo pipefail

# Use the per-user runtime directory so separate users and private tests do not
# share a predictable file in /tmp. Keep the lock inode after the run.
LOCK_FILE="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is required}/safe-update.lock"
umask 077

exec 200>"$LOCK_FILE"

if ! flock -n 200; then
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u normal "Safe update" "An update is already running." || true
    fi

    echo "✗ Another safe-update instance is already running."
    exit 1
fi

SNAPSHOT_DESC="Before system update $(date '+%Y-%m-%d %H:%M:%S')"
LOG_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/linux-setup/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$(mktemp "${LOG_DIR}/safe-update-$(date '+%Y%m%d-%H%M%S')-XXXXXXXX.log")"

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

while true; do
    sudo -n -v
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

run_update() {
    local failed=0 status
    local snapshot='OK' system='Skipped — snapshot failed' secondary='Skipped — snapshot failed'
    local artcraft_sync='Skipped — snapshot failed' artcraft_install='Skipped — snapshot failed'
    local snapshot_list='Skipped — snapshot failed'

    echo '==> Creating Btrfs snapshot...'
    notify 'Safe update' 'Creating Btrfs snapshot...'
    if sudo snapper create --description "$SNAPSHOT_DESC" --type single; then
        notify 'Safe update' 'Snapshot created. Starting updates...'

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
    else
        status=$?
        snapshot="FAILED (exit $status); no updates started"
        failed=1
    fi

    if [[ -f /var/run/reboot-required ]]; then
        echo
        echo "⚠ Reboot is recommended."
    else
        echo
        echo "✓ No reboot-required file found."
    fi

    if [[ "$snapshot" == OK ]]; then
        echo
        echo 'Available snapshots:'
        if sudo snapper list; then
            snapshot_list='OK'
        else
            status=$?
            snapshot_list="FAILED (exit $status)"
            failed=1
        fi
    fi

    printf '\n==> Safe update summary\n'
    printf '%-24s %s\n' 'Snapshot:' "$snapshot" 'System:' "$system" \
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
