#!/usr/bin/env python3
"""Apply a JSON hex patch produced by patch_nokey.py.

The patch document records absolute file offsets, so it only applies to the
exact build named by sha256_before. Every site is byte-checked before the
write; a mismatch aborts without producing output.

Usage:
    python apply_hexpatch.py <in.dylib> <patch.json> <out.dylib>
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("patch")
    ap.add_argument("out")
    args = ap.parse_args(argv[1:])

    src = Path(args.src)
    out = Path(args.out)

    doc = json.loads(Path(args.patch).read_text(encoding="utf-8"))
    data = bytearray(src.read_bytes())

    before = sha256(bytes(data))
    if before != doc["sha256_before"]:
        print(f"input sha256 {before} != expected {doc['sha256_before']}", file=sys.stderr)
        return 2

    for site in doc["patches"]:
        off = int(site["file_offset"], 16)
        want = bytes.fromhex(site["before_hex"])
        have = bytes(data[off:off + len(want)])
        if have != want:
            print(f"{site['function']} @ {off:#x}: bytes differ, refusing to patch", file=sys.stderr)
            return 3
        data[off:off + len(want)] = bytes.fromhex(site["after_hex"])
        print(f"patched {site['function']:<26} @ {off:#x} ({len(want)} bytes)")

    after = sha256(bytes(data))
    if after != doc["sha256_after"]:
        print(f"output sha256 {after} != expected {doc['sha256_after']}", file=sys.stderr)
        return 4

    out.write_bytes(bytes(data))
    print(f"wrote   {out}")
    print(f"sha256  {after}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
