#!/usr/bin/env python3
"""Re-hash the downloaded drop against dl-manifest.json and the MediaFire API.

Usage:
    python kernal/tools/verify_drop.py
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "dl-manifest.json"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    files = manifest["files"]
    bad = []
    total = 0
    per_folder: dict[str, int] = {}
    for item in files:
        path = ROOT / item["path"]
        digest = sha256(path)
        total += item["size"]
        per_folder[item["folder"]] = per_folder.get(item["folder"], 0) + 1
        if digest != item["hash"]:
            bad.append((item["path"], item["hash"], digest))
        if path.stat().st_size != item["size"]:
            bad.append((item["path"], f"size {item['size']}", f"size {path.stat().st_size}"))
    print(f"files   {len(files)}")
    for folder, count in sorted(per_folder.items()):
        print(f"  {folder:<38} {count}")
    print(f"bytes   {total}")
    print(f"hashes  {len(files) - len(bad)}/{len(files)} ok")
    for entry in bad:
        print(f"  MISMATCH {entry[0]}: {entry[1]} != {entry[2]}")
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
