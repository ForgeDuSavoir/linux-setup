#!/usr/bin/env python3
"""Regenerate the half-width gradient asset from the frozen original (zstd, b3sum)."""
import argparse
import json
from pathlib import Path
import subprocess
import zipfile

ANCHOR = 465  # Start of the original horizontal transition, measured in canvas pixels.
TILE = 256


def run(command, data):
    return subprocess.run(command, input=data, capture_output=True, check=True).stdout


def tile_hash(data):
    return run(['b3sum'], data).split()[0].decode('ascii')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('original', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()

    with zipfile.ZipFile(args.original) as archive:
        manifest = json.loads(archive.read('mask.json'))
        width, height = manifest['width'], manifest['height']
        assert (width, height) == (1920, 1080)
        surface = manifest['mask']['surface']
        assert surface['format'] == {'mode': 'Grayscale', 'sample': 'U8', 'alpha': False}
        tiles = surface['tiles']
        compressed = {t['hash']: archive.read(f"tiles/{t['hash']}.zst") for t in tiles}
    decoded = {h: run(['zstd', '-dq'], data) for h, data in compressed.items()}
    assert all(len(data) == TILE * TILE and tile_hash(data) == h for h, data in decoded.items())
    original = {(t['tx'], t['ty']): decoded[t['hash']] for t in tiles}
    output = {coordinate: bytearray(data) for coordinate, data in original.items()}
    # Keep the left plateau and the off-canvas tile padding byte-for-byte.
    # For every column to the right of the anchor, sample twice as far along
    # the existing ramp. This preserves its profile without moving the start.
    x_map = [min(width - 1, ANCHOR + 2 * (x - ANCHOR)) for x in range(ANCHOR, width)]
    for y in range(height):
        ty, line = divmod(y, TILE)
        start = line * TILE
        row = b''.join(original[tx, ty][start:start + TILE] for tx in range(8))
        for tx in range(ANCHOR // TILE, 8):
            left = max(ANCHOR, tx * TILE)
            right = min(width, (tx + 1) * TILE)
            offset = start + left - tx * TILE
            output[tx, ty][offset:offset + right - left] = bytes(
                row[x] for x in x_map[left - ANCHOR:right - ANCHOR]
            )

    used = set()
    for t in tiles:
        data = bytes(output[t['tx'], t['ty']])
        h = tile_hash(data)
        if h not in compressed:
            compressed[h] = run(['zstd', '-q', '-3'], data)
        t['hash'] = h
        used.add(h)
    with zipfile.ZipFile(args.output, 'x') as archive:
        archive.writestr(zipfile.ZipInfo('mask.json'), json.dumps(manifest, separators=(',', ':')))
        for h in sorted(used):
            archive.writestr(zipfile.ZipInfo(f'tiles/{h}.zst'), compressed[h])


if __name__ == '__main__':
    main()
