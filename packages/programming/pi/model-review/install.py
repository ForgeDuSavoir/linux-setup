#!/usr/bin/env python3
"""Install the read-only Pi model review skill; never changes Pi sessions."""
import argparse
import ctypes
import hashlib
import os
from pathlib import Path
import shutil
import stat
import tempfile

SOURCE = Path(__file__).resolve().parent
FILES = ('SKILL.md', 'inventory.mjs', 'process-check.mjs', 'apply.mjs', 'update-one.mjs')
LEGACY = {
    'SKILL.md': 'fd26825e9a126f14bad85879a4cd996739c98b7188fa880841e76a9dc5d91561',
    'inventory.mjs': '637e446fe89246ae077727191b3cfc59415c07100dd7b1a1a5ef97a7d42a5c80',
    'process-check.mjs': '52f94cc02d2b5da9b79f734d2392da180970dc82a929eea312afc35276371530',
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    home = Path.home()
    target = home / '.agents' / 'skills' / 'pi-model-review'
    print(f'Skill destination: {target}')
    if not args.apply:
        print('Plan only. No files changed.')
        return
    for parent in (home, home / '.agents', home / '.agents' / 'skills'):
        if not parent.exists():
            parent.mkdir(mode=0o700)
        info = parent.lstat()
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid():
            raise RuntimeError(f'Unsafe parent directory: {parent}')
    if target.is_symlink():
        raise RuntimeError('Refusing symlink target')
    upgrading = target.exists()
    if upgrading:
        info = target.lstat()
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid():
            raise RuntimeError('Unsafe target directory')
        existing = set(os.listdir(target))
        if any(not stat.S_ISREG((target / name).lstat().st_mode) for name in existing):
            raise RuntimeError('Unsafe existing skill files')
        if existing == set(FILES) and all((target / name).read_bytes() == (SOURCE / name).read_bytes() for name in FILES):
            print('Skill already installed and identical.')
            return
        if existing != set(LEGACY) or any(hashlib.sha256((target / name).read_bytes()).hexdigest() != checksum for name, checksum in LEGACY.items()):
            raise RuntimeError('Existing skill differs; refusing to overwrite personal files')
    staged = Path(tempfile.mkdtemp(prefix='.pi-model-review-', dir=target.parent.parent))
    keep = False
    try:
        for name in FILES:
            shutil.copyfile(SOURCE / name, staged / name)
            os.chmod(staged / name, 0o600)
        # Update only the known previous copy; preserve it outside skill discovery.
        libc = ctypes.CDLL(None, use_errno=True)
        rename = libc.renameat2
        rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
        rename.restype = ctypes.c_int
        if upgrading and (set(os.listdir(target)) != set(LEGACY) or any(not stat.S_ISREG((target / name).lstat().st_mode) or hashlib.sha256((target / name).read_bytes()).hexdigest() != checksum for name, checksum in LEGACY.items())):
            raise RuntimeError('Existing skill changed during install')
        if rename(-100, os.fsencode(staged), -100, os.fsencode(target), 2 if upgrading else 1) != 0:
            code = ctypes.get_errno()
            raise OSError(code, os.strerror(code), str(target))
        if upgrading:
            keep = True
            print(f'Previous skill saved in {staged}')
    finally:
        if not keep and staged.exists():
            shutil.rmtree(staged)
    print('Installed. Existing Pi processes need /reload to discover the skill.')


if __name__ == '__main__':
    main()
