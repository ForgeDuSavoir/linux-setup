#!/usr/bin/env python3
"""Backup-first recovery for the asar/node-gyp/semver Pacman file conflicts."""
import argparse
import collections
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile

PREFIXES = {
    'asar': '/usr/lib/node_modules/@electron/asar/',
    'node-gyp': '/usr/lib/node_modules/node-gyp/',
    'semver': '/usr/lib/node_modules/semver/',
}
PACMAN = '/usr/bin/pacman'
DB_LOCK = Path('/var/lib/pacman/db.lck')


def command(*args):
    return subprocess.check_output(args, text=True, env={**os.environ, 'LC_ALL': 'C'})


def plan(log):
    if DB_LOCK.exists():
        raise RuntimeError('Pacman transaction in progress')
    entries = {}
    for package, name in re.findall(r'^([^:\n]+): (/[^\n]+) exists in filesystem$', log.read_text(), re.M):
        path = Path(name)
        if not name.startswith(PREFIXES.get(package, '\0')) or '..' in path.parts or str(path) != name:
            raise RuntimeError(f'Unexpected conflict: {package}: {name}')
        if path in entries:
            raise RuntimeError(f'Duplicate conflict: {path}')
        entries[path] = package
    if not entries:
        raise RuntimeError('No matching conflicts found')
    installed_files = set(command(PACMAN, '-Qlq').splitlines())
    listed = {}
    for package in set(entries.values()):
        uri = command(PACMAN, '-Sddp', '--print-format', '%l', '--', package).strip()
        filename = uri.rsplit('/', 1)[-1]
        if not filename.startswith(package + '-') or not filename.endswith('.pkg.tar.zst'):
            raise RuntimeError(f'Unexpected archive name for {package}')
        archive = Path('/var/cache/pacman/pkg') / filename
        if not archive.is_file():
            raise RuntimeError(f'Missing cached replacement package: {archive}')
        listed[package] = {Path('/') / n.removeprefix('./') for n in command('/usr/bin/bsdtar', '-tf', str(archive)).splitlines()}
    records = {}
    for path, package in entries.items():
        if str(path) in installed_files or path not in listed[package]:
            raise RuntimeError(f'Owned file or absent from replacement package: {path}')
        # Never traverse redirected ancestors or change a symlink or hardlink.
        for parent in path.parents:
            info = parent.lstat()
            if not stat.S_ISDIR(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022:
                raise RuntimeError(f'Unexpected ancestor: {parent}')
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or info.st_nlink != 1:
            raise RuntimeError(f'Unexpected conflict file: {path}')
        records[path] = info
    return records, collections.Counter(entries.values())


def same_file(path, before):
    now = path.lstat()
    return all(getattr(now, field) == getattr(before, field) for field in (
        'st_dev', 'st_ino', 'st_mode', 'st_uid', 'st_nlink', 'st_size', 'st_mtime_ns', 'st_ctime_ns'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('log', type=Path)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    if args.apply and os.geteuid() != 0:
        parser.error('--apply requires root; run it from your own terminal with sudo')
    records, counts = plan(args.log)
    print(f'{len(records)} verified unowned conflicts: {dict(sorted(counts.items()))}')
    if not args.apply:
        print('Read-only plan; no files changed.')
        return
    # Cooperate with Pacman: refuse concurrent transactions through its lock.
    with DB_LOCK.open('x'):
        pass
    try:
        installed_files = set(command(PACMAN, '-Qlq').splitlines())
        if any(str(p) in installed_files or not same_file(p, info) for p, info in records.items()):
            raise RuntimeError('Conflict files changed; no repair applied')
        backup = Path(tempfile.mkdtemp(prefix='safe-update-node-conflicts-', dir='/var/lib'))
        print(f'Private backup: {backup}', flush=True)
        for path in records:
            dest = backup / path.relative_to('/')
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, dest)
            with dest.open('rb') as saved:
                if saved.read() != path.read_bytes():
                    raise RuntimeError(f'Backup mismatch: {path}')
                os.fsync(saved.fileno())
        if any(not same_file(p, info) for p, info in records.items()):
            raise RuntimeError('Conflict files changed during backup; none removed')
        for path in records:
            path.unlink()
        print('Verified files taken out of the way. No packages installed; the backup is retained.')
    finally:
        DB_LOCK.unlink()


if __name__ == '__main__':
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError) as e:
        raise SystemExit(f'Repair stopped: {e}')
