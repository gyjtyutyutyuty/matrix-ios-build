#!/usr/bin/env python3
"""Read the entitlements blob out of a thin 64-bit Mach-O code signature.

Used to re-sign a patched binary with the entitlements it already had, so the
signature we write says the same thing the original one did.

    python kernal/tools/machosig.py <macho> [--out ent.plist]
"""

from __future__ import annotations

import argparse
import pathlib
import struct
import sys

LC_CODE_SIGNATURE = 0x1D
CSMAGIC_EMBEDDED_SIGNATURE = 0xFADE0CC0
CSMAGIC_ENTITLEMENTS = 0xFADE7171


def code_signature_range(data: bytes) -> tuple[int, int] | None:
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == LC_CODE_SIGNATURE:
            dataoff, datasize = struct.unpack_from("<II", data, off + 8)
            return dataoff, datasize
        off += size
    return None


def entitlements(data: bytes) -> bytes | None:
    rng = code_signature_range(data)
    if not rng:
        return None
    base, size = rng
    blob = data[base : base + size]
    if len(blob) < 12:
        return None
    magic, _length, count = struct.unpack_from(">III", blob, 0)
    if magic != CSMAGIC_EMBEDDED_SIGNATURE:
        return None
    for i in range(count):
        slot_type, slot_off = struct.unpack_from(">II", blob, 12 + i * 8)
        if slot_type != 5:  # CSSLOT_ENTITLEMENTS
            continue
        slot_magic, slot_len = struct.unpack_from(">II", blob, slot_off)
        if slot_magic != CSMAGIC_ENTITLEMENTS or slot_len < 8:
            return None
        return blob[slot_off + 8 : slot_off + slot_len]
    return None


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("macho")
    ap.add_argument("--out", default=None)
    args = ap.parse_args(argv)

    data = pathlib.Path(args.macho).read_bytes()
    ent = entitlements(data)
    if not ent:
        print("no entitlements blob")
        return 1
    if args.out:
        pathlib.Path(args.out).write_bytes(ent)
        print(f"wrote {args.out} ({len(ent)} bytes)")
    else:
        sys.stdout.write(ent.decode("utf-8", "replace"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
