#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEMP_DIR"' EXIT

export SNAPSHOT_UUID=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee
mkdir "$TEMP_DIR/bin"
cat > "$TEMP_DIR/bin/sudo" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    'snapper -c root list') echo 'Snapper fixture: snapshot #123' ;;
    'snapper --csvout -c root list --columns number') printf 'number\n0\n"%s"\n' "${TEST_SNAPPER_ID:-123}" ;;
    'btrfs subvolume show /.snapshots/123/snapshot')
        [[ ${TEST_SOURCE:-present} == present ]] || exit 1
        printf '    UUID: %s\n' "$SNAPSHOT_UUID"
        ;;
    'btrfs property get -ts /.snapshots/123/snapshot ro') printf 'ro=%s\n' "${TEST_READONLY:-true}" ;;
    'btrfs subvolume show /')
        printf '    UUID: 01234567-aaaa-bbbb-cccc-0123456789ab\n    Parent UUID: %s\n' "${TEST_PARENT:-$SNAPSHOT_UUID}"
        ;;
    'btrfs subvolume show /.snapshots') echo '    Subvolume ID: 300' ;;
    'btrfs subvolume show /var/lib/portables')
        [[ ${TEST_NESTED:-present} == present ]] || exit 1
        echo '    Subvolume ID: 301'
        ;;
    'btrfs subvolume show /var/lib/machines') echo '    Subvolume ID: 302' ;;
    'test -d /.snapshots/123/snapshot/var/lib/pacman/local') [[ ${TEST_SNAPSHOT_DB:-present} == present ]] ;;
    'test -d /boot'|'test -d /var/lib/pacman') ;;
    'test -d /usr/lib/modules/fixture-kernel') [[ ${TEST_MODULES:-present} == present ]] ;;
    'grep -Eq '*'/boot/grub/grub.cfg')
        [[ ${TEST_MENU:-present} == present ]] || exit 1
        grep -Eq "$3" <<< '    configfile "${prefix}/grub-btrfs.cfg"'
        ;;
    'grep -Eq '*'/boot/grub/grub-btrfs.cfg')
        grep -Eq "$3" <<< "    linux \"/@/.snapshots/123/snapshot/boot/vmlinuz-linux-cachyos\" rootflags=defaults,subvol=\"@/.snapshots/${TEST_GRUB_ID:-123}/snapshot\""
        ;;
    *) echo "Unexpected sudo call: $*" >&2; exit 99 ;;
esac
EOF
cat > "$TEMP_DIR/bin/findmnt" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    '-nro FSTYPE,FSROOT,VFS-OPTIONS -T /') echo "${TEST_MOUNT:-btrfs /@ rw,noatime}" ;;
    '-nro TARGET -T /.snapshots'|'-nro TARGET -T /var/lib/portables'|'-nro TARGET -T /var/lib/machines'|'-nro TARGET -T /boot') echo / ;;
    '-nro TARGET -T /var/lib/pacman') echo "${TEST_DB_MOUNT:-/}" ;;
    '-nro FSTYPE -M /boot/efi') echo "${TEST_EFI:-vfat}" ;;
    *) exit 99 ;;
esac
EOF
printf '#!/usr/bin/env bash\necho fixture-kernel\n' > "$TEMP_DIR/bin/uname"
printf '#!/usr/bin/env bash\n[[ "$*" == -Qq ]] && printf "%%s" "${TEST_PACKAGES-fixture-package}"\n' > "$TEMP_DIR/bin/pacman"
# --check may look up this tool but must never execute it.
printf '#!/usr/bin/env bash\necho "Unexpected Btrfs Assistant call" >&2\nexit 99\n' > "$TEMP_DIR/bin/btrfs-assistant"
chmod +x "$TEMP_DIR/bin/"*
for tool in bash awk grep; do
    ln -s "$(command -v "$tool")" "$TEMP_DIR/bin/$tool"
done

check() {
    local expected="$1" pattern="$2" rc=0
    shift 2
    env PATH="$TEMP_DIR/bin" "$@" > "$TEMP_DIR/output" 2>&1 || rc=$?
    if [[ "$rc" != "$expected" ]] || ! grep -Fq -- "$pattern" "$TEMP_DIR/output" ||
        grep -q '^Unexpected ' "$TEMP_DIR/output"; then
        printf 'Unexpected result: exit %s (wanted %s), output:\n' "$rc" "$expected" >&2
        grep '^' "$TEMP_DIR/output" >&2 || true
        exit 1
    fi
}

script="$SCRIPT_DIR/rollback-snapshot.sh"
check 0 'Snapper fixture: snapshot #123' bash "$script"
check 0 'Usage:' bash "$script" --help
check 2 'Usage:' bash "$script" --check
check 2 'Usage:' bash "$script" --check 0
check 2 'Usage:' bash "$script" --verify 123 extra
check 0 'GRUB lists snapshot #123' bash "$script" --check 123
check 1 'does not exist' TEST_SNAPPER_ID=1234 bash "$script" --check 123
check 1 'Not a readable Btrfs subvolume' TEST_SOURCE=missing bash "$script" --check 123
check 1 'is not read-only' TEST_READONLY=false bash "$script" --check 123
check 1 'lacks a local Pacman database' TEST_SNAPSHOT_DB=missing bash "$script" --check 123
check 1 'normal Btrfs @ boot' TEST_MOUNT='btrfs /@/.snapshots/123/snapshot ro' bash "$script" --check 123
check 1 'does not load the snapshot menu' TEST_MENU=missing bash "$script" --check 123
check 1 'No GRUB boot entry targets snapshot #123' TEST_GRUB_ID=1234 bash "$script" --check 123
check 1 'Expected a separate EFI partition' TEST_EFI=ext4 bash "$script" --check 123
check 0 'Verified: writable @ was restored from #123' bash "$script" --verify 123
check 1 'not a direct Btrfs snapshot' TEST_PARENT=- bash "$script" --verify 123
check 1 'Missing nested Btrfs subvolume' TEST_NESTED=missing bash "$script" --verify 123
check 1 'No modules for the running kernel' TEST_MODULES=missing bash "$script" --verify 123
check 1 '/var/lib/pacman must be inside @' TEST_DB_MOUNT=/var/lib/pacman bash "$script" --verify 123
check 1 'package database is empty' TEST_PACKAGES= bash "$script" --verify 123
echo 'Rollback diagnostics passed; no actual restore or boot changes.'
