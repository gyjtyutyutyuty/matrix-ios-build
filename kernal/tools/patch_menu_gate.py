#!/usr/bin/env python3
"""Disable the bundle-integrity card in the shipped KernalMenu binary.

The vendor menu computes an ECDSA-signed digest of every bundle file and, on
mismatch, paints a full-screen "Instalación no válida" poster and raises
KernalAppUpdateAccessBlocked(). Any rebuild, re-sign or dylib patch changes
the digest, so the card is guaranteed on every non-owner copy.

KUMandatoryUpdate's verifyIntegrity block captures two bytes: valid at +0x28
and reportable at +0x29. Patching the five reads of the captured `valid` byte
makes the block behave as a successful verification while leaving the rest of
the method untouched:

    0x2fa70  ldrb w2, [x19, #0x28]   arg for setIntegrityValid:
    0x2fa88  ldrb w8, [x19, #0x28]   event level / outcome
    0x2fafc  ldrb w8, [x19, #0x28]   cancel + status branch
    0x2fb44  ldrb w8, [x19, #0x28]   securityReporter resolved branch
    0x2fb64  ldrb w8, [x19, #0x28]   KGRAcceptTrustedPolicy + check branch
    0x2fc20  ldrb w8, [x19, #0x28]   report path re-check

The last site is in `-render` (0x31980). It drops KUPolicyStore's blocked flag,
so a cached mandatory policy cannot paint the update poster either:

    0x319d8  bl objc_msgSend(blocked)  ->  mov w0,#0

Usage:
    python kernal/tools/patch_menu_gate.py <in.ipa> <out.ipa>
"""
from __future__ import annotations

import hashlib
import json
import struct
import sys
import zipfile
from pathlib import Path

MENU_ENTRY = "Payload/Documentos.app/Frameworks/KernalMenu.framework/KernalMenu"
MENU_SHA256 = "c41dceeb58dbcd2e5a432fa419232ab24c1a5fad4f098ed090e72deeff7dc9fa"
ZIP_DATE = (2026, 1, 1, 0, 0, 0)

# va -> (expected 4 bytes, replacement word, label)
SITES = {
    0x2FA70: ("62a24039", 0x52800022, "setIntegrityValid: argument"),
    0x2FA88: ("68a24039", 0x52800028, "integrity.result event level"),
    0x2FAFC: ("68a24039", 0x52800028, "cancel/status branch"),
    0x2FB44: ("68a24039", 0x52800028, "securityReporter resolved branch"),
    0x2FB64: ("68a24039", 0x52800028, "policy accept + check branch"),
    0x2FC20: ("68a24039", 0x52800028, "report path re-check"),
    0x319D8: ("1a9d0094", 0x52800000, "KUPolicyStore blocked ignored in render"),
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def patch_menu(data: bytes) -> tuple[bytes, list[dict]]:
    before = sha256(data)
    if before != MENU_SHA256:
        raise SystemExit(f"KernalMenu sha256 {before} != expected {MENU_SHA256}; layout changed")

    out = bytearray(data)
    report = []
    for va, (expect_hex, word, label) in SITES.items():
        expect = bytes.fromhex(expect_hex)
        have = bytes(out[va:va + 4])
        if have != expect:
            raise SystemExit(f"{label} at {va:#x}: {have.hex()} != {expect.hex()}")
        struct.pack_into("<I", out, va, word)
        report.append({
            "va": hex(va),
            "label": label,
            "before_hex": have.hex(),
            "after_hex": bytes(out[va:va + 4]).hex(),
        })
    return bytes(out), report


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

    with zipfile.ZipFile(src) as z:
        infos = z.infolist()
        payload = [(info, z.read(info.filename) if not info.is_dir() else b"") for info in infos]

    index = next((i for i, (info, _) in enumerate(payload) if info.filename == MENU_ENTRY), None)
    if index is None:
        raise SystemExit(f"{MENU_ENTRY} not found in {src}")

    original = payload[index][1]
    patched, sites = patch_menu(original)

    entries = []
    for i, (info, data) in enumerate(payload):
        entries.append((info, patched if i == index else data))

    write_ipa(dst, entries)

    receipt = {
        "status": "MENU_GATE_DISABLED_UNSIGNED",
        "input": str(src),
        "input_sha256": sha256(src.read_bytes()),
        "output": str(dst),
        "output_sha256": sha256(dst.read_bytes()),
        "menu_entry": MENU_ENTRY,
        "menu_sha256_before": sha256(original),
        "menu_sha256_after": sha256(patched),
        "sites": sites,
    }
    dst.with_suffix(".receipt.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")

    print(f"patched  {MENU_ENTRY}")
    for site in sites:
        print(f"  {site['va']}  {site['label']:<38} {site['before_hex']} -> {site['after_hex']}")
    print(f"menu     {receipt['menu_sha256_before']} -> {receipt['menu_sha256_after']}")
    print(f"wrote    {dst}")
    print(f"sha256   {receipt['output_sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
