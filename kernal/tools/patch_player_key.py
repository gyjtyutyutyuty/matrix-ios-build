#!/usr/bin/env python3
"""Point the in-app FreeFire player API client at a live subscription key.

Both binaries embed the same 33-byte provider key, XOR 0xa7, decoded at run
time into a stack buffer and sent as the `x-api-key` header (KernalCompatLegacy
also reuses the buffer for the `&api=` query value on /api/v1/stats):

    libFFAssets.dylib            __FFLAB __const  0x47134
    KernalCompatLegacy           __const          0xe58180

The shipped key expired on 2026-10-01 (provider AUTH_004), so every player
lookup returned 401/403 and the stats cards fell back to "Estadísticas no
disponibles". This replaces the encoded blob in both entries with the live
key, which has the same 33-byte length, so no offsets move.

Usage:
    python kernal/tools/patch_player_key.py <in.ipa> <out.ipa>
"""
from __future__ import annotations

import hashlib
import json
import sys
import zipfile
from pathlib import Path

ZIP_DATE = (2026, 1, 1, 0, 0, 0)
MASK = 0xA7

OLD_KEY = b"ffc_mp0k0w5c_mgyhrsfx7fx00dtsc0bn"
NEW_KEY = b"ffc_mwwu1r2u_lar6c71ybmkf040kukcb"

ENTRIES = {
    "Payload/Documentos.app/Frameworks/libFFAssets.dylib": {
        "sha256": "3f3e0fc03ac572b39fe759b26cc20976654ba1deb26bef7c67a147228bcb440f",
        "offset": 0x47134,
        "label": "libFFAssets __FFLAB __const",
    },
    "Payload/Documentos.app/Frameworks/KernalCompatLegacy.framework/KernalCompatLegacy": {
        "sha256": "a1dc5b8e9a26fff7c82d5a2f1cd71c3fab9aeaecdf5862568e659dedc5a90a46",
        "offset": 0xE58180,
        "label": "KernalCompatLegacy __const",
    },
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def encode(key: bytes) -> bytes:
    return bytes(b ^ MASK for b in key)


def patch_entry(data: bytes, offset: int, label: str) -> tuple[bytes, dict]:
    old = encode(OLD_KEY)
    new = encode(NEW_KEY)
    if len(old) != len(new):
        raise SystemExit("key length changed; blob offsets would shift")

    found = data.count(old)
    if found != 1:
        raise SystemExit(f"{label}: encoded key occurs {found} times, expected 1")
    if data.find(old) != offset:
        raise SystemExit(f"{label}: encoded key at {data.find(old):#x}, expected {offset:#x}")

    out = bytearray(data)
    out[offset:offset + len(old)] = new
    return bytes(out), {
        "offset": hex(offset),
        "label": label,
        "old_key_sha256": sha256(OLD_KEY),
        "new_key_sha256": sha256(NEW_KEY),
        "blob_before": old.hex(),
        "blob_after": new.hex(),
    }


def write_ipa(path: Path, entries: list[tuple[zipfile.ZipInfo, bytes]]) -> None:
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for src, data in entries:
            info = zipfile.ZipInfo(src.filename, date_time=ZIP_DATE)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = src.external_attr
            z.writestr(info, data, compresslevel=1)


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2

    src = Path(argv[1])
    dst = Path(argv[2])

    if len(NEW_KEY) != len(OLD_KEY):
        raise SystemExit(f"new key is {len(NEW_KEY)} bytes, expected {len(OLD_KEY)}")

    with zipfile.ZipFile(src) as z:
        infos = z.infolist()
        payload = [(info, z.read(info.filename) if not info.is_dir() else b"") for info in infos]

    patched: dict[str, bytes] = {}
    sites: list[dict] = []
    for entry, spec in ENTRIES.items():
        index = next((i for i, (info, _) in enumerate(payload) if info.filename == entry), None)
        if index is None:
            raise SystemExit(f"{entry} not found in {src}")
        original = payload[index][1]
        before = sha256(original)
        if before != spec["sha256"]:
            raise SystemExit(f"{entry} sha256 {before} != expected {spec['sha256']}; layout changed")
        data, site = patch_entry(original, spec["offset"], spec["label"])
        site["entry"] = entry
        site["sha256_before"] = before
        site["sha256_after"] = sha256(data)
        sites.append(site)
        patched[entry] = data

    entries = [(info, patched.get(info.filename, data)) for info, data in payload]
    write_ipa(dst, entries)

    receipt = {
        "status": "PLAYER_API_KEY_CURRENT",
        "input": str(src),
        "input_sha256": sha256(src.read_bytes()),
        "output": str(dst),
        "output_sha256": sha256(dst.read_bytes()),
        "key_suffix": NEW_KEY[-8:].decode("ascii"),
        "sites": sites,
    }
    dst.with_suffix(".receipt.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")

    print(f"patched  player API key ({len(OLD_KEY)} bytes, xor {MASK:#x})")
    for site in sites:
        print(f"  {site['label']:<34} {site['offset']}  {site['sha256_before'][:12]} -> {site['sha256_after'][:12]}")
    print(f"key      ...{receipt['key_suffix']}")
    print(f"wrote    {dst}")
    print(f"sha256   {receipt['output_sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
