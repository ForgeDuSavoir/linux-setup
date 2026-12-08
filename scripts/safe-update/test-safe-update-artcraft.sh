#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEMP_DIR"' EXIT
export HOME="$TEMP_DIR/home" XDG_RUNTIME_DIR="$TEMP_DIR/runtime" XDG_STATE_HOME="$TEMP_DIR/state"
export XDG_CONFIG_HOME="$TEMP_DIR/config" XDG_DATA_HOME="$TEMP_DIR/data" XDG_DATA_DIRS="$TEMP_DIR/data" XDG_CACHE_HOME="$TEMP_DIR/cache"
export TEST_CALLS="$TEMP_DIR/calls"
mkdir -p "$TEMP_DIR/bin" "$HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
cat > "$TEMP_DIR/bin/sudo" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    '-n -v') exit 1 ;;
    '-v') exit "${TEST_SUDO:-0}" ;;
    'snapper -c root create --type single --print-number --cleanup-algorithm number --userdata important=yes,source=safe-update --description Before system update '*)
        echo snapshot >> "$TEST_CALLS"
        printf '%s\n' "${TEST_SNAPSHOT_ID-123}"
        exit "${TEST_SNAPSHOT:-0}"
        ;;
    'snapper -c root list') echo list >> "$TEST_CALLS"; exit "${TEST_LIST:-0}" ;;
    'grub-mkconfig -o /boot/grub/grub.cfg') echo grub >> "$TEST_CALLS"; exit "${TEST_GRUB:-0}" ;;
    'grep -Eq '*'/boot/grub/grub.cfg')
        echo menu >> "$TEST_CALLS"
        [[ ${TEST_MENU:-yes} == yes ]] || exit 1
        grep -Eq "$3" <<< '    configfile "${prefix}/grub-btrfs.cfg"'
        ;;
    'grep -Eq '*'/boot/grub/grub-btrfs.cfg')
        echo entry >> "$TEST_CALLS"
        grep -Eq "$3" <<< "        linux \"/@/.snapshots/123/snapshot/boot/vmlinuz-linux-cachyos\" rootflags=defaults,subvol=\"@/.snapshots/${TEST_GRUB_ID-123}/snapshot\""
        ;;
    'pacman -Syu --noconfirm') [[ $(umask) == 0022 ]] || exit 99; echo pacman >> "$TEST_CALLS"; exit "${TEST_SYSTEM:-0}" ;;
    *) exit 99 ;;
esac
EOF
cat > "$TEMP_DIR/bin/findmnt" <<'EOF'
#!/usr/bin/env bash
[[ "$*" == '-nro FSTYPE,FSROOT,VFS-OPTIONS -T /' ]] || exit 99
printf '%s\n' "${TEST_MOUNT-btrfs /@ rw,noatime}"
EOF
cat > "$TEMP_DIR/bin/paru" <<'EOF'
#!/usr/bin/env bash
[[ "$*" == '--pacman pacman -Syu --noconfirm' && $(umask) == 0022 ]] || exit 99
echo system >> "$TEST_CALLS"
exit "${TEST_SYSTEM:-0}"
EOF
cat > "$TEMP_DIR/bin/topgrade" <<'EOF'
#!/usr/bin/env bash
[[ "$*" == '--disable system' && $(umask) == 0022 ]] || exit 99
echo secondary >> "$TEST_CALLS"
exit "${TEST_SECONDARY:-0}"
EOF
cat > "$TEMP_DIR/bin/sync-artcraft-releases" <<'EOF'
#!/usr/bin/env bash
[[ $(umask) == 0022 ]] || exit 99
echo sync >> "$TEST_CALLS"
exit "${TEST_SYNC:-0}"
EOF
cat > "$TEMP_DIR/bin/install-artcraft-releases" <<'EOF'
#!/usr/bin/env bash
[[ $(umask) == 0022 ]] || exit 99
echo install >> "$TEST_CALLS"
exit "${TEST_INSTALL:-0}"
EOF
cat > "$TEMP_DIR/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
exit 1 # An unavailable notification server must not affect the outcome.
EOF
chmod +x "$TEMP_DIR/bin/"*
for tool in bash date flock grep mkdir mktemp tee; do
    ln -s "$(command -v "$tool")" "$TEMP_DIR/bin/$tool"
done

check() {
    local expected_rc="$1" expected_calls="$2" pattern="$3" rc=0
    shift 3
    : > "$TEST_CALLS"
    (umask "${CALLER_UMASK:-077}"; printf '\n' | env PATH="$TEMP_DIR/bin" "$@" bash "$SCRIPT_DIR/safe-update.sh") > "$TEMP_DIR/output" 2>&1 || rc=$?
    if [[ $rc != "$expected_rc" || "$(paste -sd' ' "$TEST_CALLS")" != "$expected_calls" ]] || ! grep -Eq "$pattern" "$TEMP_DIR/output"; then
        printf 'Unexpected result (exit %s; expected %s; pattern: %s)\n' "$rc" "$expected_rc" "$pattern" >&2
        tail -n 30 "$TEMP_DIR/output" >&2
        exit 1
    fi
}

ready='snapshot grub menu entry'
CALLER_UMASK=000 check 0 "$ready system secondary sync install list" '^ArtCraft installation: +OK'
grep -Eq '^GRUB snapshot entry: +OK \(#123\)' "$TEMP_DIR/output"
grep -Eq '^Snapshot: +OK \(#123\)' "$TEMP_DIR/output"
check 1 "$ready system secondary list" '^ArtCraft installation: +Skipped — system update failed' TEST_SYSTEM=4
check 1 "$ready system secondary sync install list" '^Topgrade \(secondary\): +FAILED \(exit 42;' TEST_SECONDARY=42
check 1 "$ready system secondary sync list" '^ArtCraft installation: +Skipped — release synchronization failed' TEST_SYNC=5
check 1 "$ready system secondary sync install list" '^ArtCraft installation: +FAILED \(exit 6\)' TEST_INSTALL=6
check 1 "$ready system secondary sync install list" '^Snapshot list: +FAILED' TEST_LIST=2
check 1 'snapshot' '^Snapshot: +FAILED .*no updates started' TEST_SNAPSHOT=2
check 1 'snapshot' '^Snapshot: +FAILED .*invalid ID' TEST_SNAPSHOT_ID='123 garbage'
check 1 'snapshot grub list' '^GRUB snapshot entry: +FAILED.*#123 retained' TEST_GRUB=2
check 1 'snapshot grub menu list' 'does not load the grub-btrfs snapshot menu' TEST_MENU=no
check 1 "$ready list" 'No GRUB boot entry targets Snapper snapshot #123' TEST_GRUB_ID=1234
check 1 '' '^Snapshot: +FAILED.*mounted read-write' TEST_MOUNT='btrfs /@ ro,noatime'
check 1 '' '^Snapshot: +FAILED.*mounted read-write' TEST_MOUNT='btrfs /@/.snapshots/123/snapshot rw,noatime'
check 1 '' 'Requesting sudo access' TEST_SUDO=1
mv "$TEMP_DIR/bin/paru" "$TEMP_DIR/paru"
check 0 "$ready pacman secondary sync install list" '^System: +OK'
check 1 "$ready pacman secondary list" '^System: +FAILED \(exit 4\)' TEST_SYSTEM=4
mv "$TEMP_DIR/paru" "$TEMP_DIR/bin/paru"
rm "$TEMP_DIR/bin/install-artcraft-releases"
check 1 "$ready system secondary list" '^ArtCraft installation: +FAILED — missing ArtCraft helper'

[[ $(stat -c %a "$XDG_RUNTIME_DIR/safe-update.lock") == 600 ]]
[[ $(stat -c %a "$XDG_STATE_HOME/linux-setup/logs") == 700 ]]
for log in "$XDG_STATE_HOME/linux-setup/logs/"*.log; do
    [[ $(stat -c %a "$log") == 600 ]]
done
exec 9>"$XDG_RUNTIME_DIR/safe-update.lock"
flock 9
check 1 '' 'Another safe-update instance is already running'
flock -u 9
[[ $(grep -l 'Safe update summary' "$XDG_STATE_HOME/linux-setup/logs/"*.log | wc -l) == 16 ]]
echo 'Safe update: permissions, Snapper and GRUB gating, update stages and locking passed; no real updates.'
