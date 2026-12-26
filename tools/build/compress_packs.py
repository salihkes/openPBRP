"""Writes a brotli copy beside each pack; the server sends it to every browser that accepts one."""

import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import brotli

ROOT = Path(__file__).resolve().parents[2]
BLOBS = Path("server/assets/blobs")
PACK = "*.pck"
SUFFIX = ".br"
QUALITY = 11
# The largest window every browser reads: 16 MiB.
WINDOW_BITS = 24


def compress(pack):
    """Bytes saved by the copy written beside the pack; 0 when it would be no smaller."""
    plain = pack.read_bytes()
    packed = brotli.compress(plain, quality=QUALITY, lgwin=WINDOW_BITS)
    if len(packed) >= len(plain):
        return 0
    pack.with_name(pack.name + SUFFIX).write_bytes(packed)
    return len(plain) - len(packed)


def compress_all(folder):
    """Compresses every pack in the folder that has no copy yet; returns how many it wrote."""
    waiting = [pack for pack in sorted(folder.glob(PACK))
               if not pack.with_name(pack.name + SUFFIX).exists()]
    with ThreadPoolExecutor() as pool:
        saved = list(pool.map(compress, waiting))
    written = sum(1 for bytes_saved in saved if bytes_saved)
    print(f"compressed {written} packs, {sum(saved) / 1e6:.1f} MB smaller to send")
    return written


if __name__ == "__main__":
    compress_all(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / BLOBS)
