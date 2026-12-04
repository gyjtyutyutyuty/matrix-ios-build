#!/usr/bin/env python3
"""Open the KERNAL Bile bridge OS gate to the whole declared matrix.

`KernalCompat.framework/KernalCompat` carries a compiled `_KBBAllowed` that
only accepts iOS 27.2 build 24B119. That rejects 27.0.1 (24A445/24A446) and
26.7.x before the MCM escape is even attempted, so `KCPrepare` returns
`BILE_OS_BUILD_NOT_MATCHED` and the file replace/restore path never runs.

The gate sits at file offset 0x4cc4 in the thin arm64 image. This tool
replaces the version/build tail with the same matrix the app advertises:
iOS 26.7.x (patch <= 3) and iOS 27.0-27.3.x. The surrounding client check,
policy gate, stack canary and error strings stay untouched. The patched
framework is re-signed ad-hoc with rcodesign.

    python kernal/tools/patch_bile_gate.py \
        --ipa out/_KERNAL_APIS.ipa \
        --rcodesign tools/rcodesign/.../rcodesign.exe \
        --out out/_KERNAL_APIS_BILE27.ipa
"""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import struct
import subprocess
import sys
import tempfile
import zipfile

COMPAT_MEMBER = "Frameworks/KernalCompat.framework/KernalCompat"
GATE_OFFSET = 0x4CC4
GATE_END = 0x4D24
MH_MAGIC_64 = 0xFEEDFACF
CPU_TYPE_ARM64 = 0x0100000C
NOP = 0xD503201F

# Assembled with keystone at 0x4cc4; the last instruction branches back to
# the untouched canary check at 0x4c44.
PATCHED = bytes.fromhex(
    "00008052"  # mov w0, #0
    "e80340f9"  # ldr x8, [sp]
    "1f6900f1"  # cmp x8, #26
    "e0000054"  # b.eq 0x4cec
    "1f6d00f1"  # cmp x8, #27
    "81010054"  # b.ne 0x4d08
    "e80740f9"  # ldr x8, [sp, #8]
    "1f0d00f1"  # cmp x8, #3
    "28010054"  # b.hi 0x4d08
    "07000014"  # b 0x4d04
    # 0x4cec
    "e80740f9"  # ldr x8, [sp, #8]
    "1f1d00f1"  # cmp x8, #7
    "a1000054"  # b.ne 0x4d08
    "e80b40f9"  # ldr x8, [sp, #0x10]
    "1f0d00f1"  # cmp x8, #3
    "48000054"  # b.hi 0x4d08
    # 0x4d04
    "20008052"  # mov w0, #1
    # 0x4d08
    "cfffff17"  # b 0x4c44
)

ORIGINAL = bytes.fromhex(
    "00008052"
    "e80340f9"
    "1f6d00f1"
    "a1fbff54"
    "e80740f9"
    "1f0900f1"
    "41fbff54"
    "200000d0"
    "00c82f91"
    "e1830091"
    "e2630091"
    "030080d2"
    "040080d2"
    "fc120094"
    "20faff35"
    "e82340b9"
    "e93342b8"
    "4a868652"
    "4a28a672"
    "1f010a6b"
    "28268652"
    "2807a072"
    "2001487a"
    "e0179f1a"
)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sign_ad_hoc(rcodesign: pathlib.Path, path: pathlib.Path, identifier: str) -> None:
    result = subprocess.run(
        [str(rcodesign), "sign", "--binary-identifier", identifier, str(path)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise SystemExit(f"rcodesign failed on {path}:\n{result.stdout}\n{result.stderr}")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--rcodesign", default=None, help="re-sign the patched framework ad-hoc")
    args = ap.parse_args(argv)

    ipa = pathlib.Path(args.ipa)
    with zipfile.ZipFile(ipa) as z:
        names = z.namelist()
        apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2})
        apps = [a for a in apps if a.endswith(".app")]
        if len(apps) != 1:
            raise SystemExit(f"expected one app, found {apps}")
        app = apps[0]
        member = f"Payload/{app}/{COMPAT_MEMBER}"
        if member not in names:
            raise SystemExit(f"compat framework not found: {member}")

        binary = z.read(member)
        if len(binary) < GATE_END or struct.unpack_from("<I", binary, 0)[0] != MH_MAGIC_64:
            raise SystemExit("KernalCompat is not a thin 64-bit Mach-O")
        if struct.unpack_from("<I", binary, 4)[0] != CPU_TYPE_ARM64:
            raise SystemExit("KernalCompat is not arm64")

        current = binary[GATE_OFFSET:GATE_END]
        already = current[: len(PATCHED)] == PATCHED and current[len(PATCHED):] == b"\x1f\x20\x03\xd5" * ((GATE_END - GATE_OFFSET - len(PATCHED)) // 4)
        if not already and current != ORIGINAL:
            raise SystemExit(
                "unexpected gate bytes; refusing to patch\n"
                f"  at 0x{GATE_OFFSET:x}: {current.hex()}"
            )

        patched = bytearray(binary)
        patched[GATE_OFFSET:GATE_OFFSET + len(PATCHED)] = PATCHED
        pad_start = GATE_OFFSET + len(PATCHED)
        for off in range(pad_start, GATE_END, 4):
            struct.pack_into("<I", patched, off, NOP)
        patched = bytes(patched)

        if args.rcodesign:
            with tempfile.TemporaryDirectory() as td:
                work = pathlib.Path(td) / "KernalCompat"
                work.write_bytes(patched)
                sign_ad_hoc(pathlib.Path(args.rcodesign), work, "com.jvztxn.kernal.compat")
                patched = work.read_bytes()
                if patched[GATE_OFFSET:GATE_OFFSET + len(PATCHED)] != PATCHED:
                    raise SystemExit("signing rewrote the patched gate")

        out = pathlib.Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        if out.exists():
            out.unlink()

        written = 0
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as dst:
            for info in z.infolist():
                if info.filename in ("Payload/", f"Payload/{app}/"):
                    continue
                if "/_CodeSignature/" in info.filename:
                    continue
                payload = patched if info.filename == member else z.read(info.filename)
                zi = zipfile.ZipInfo(info.filename, date_time=(2026, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                mode = 0o755 if (info.external_attr >> 16) & 0o111 else 0o644
                zi.external_attr = (0o100000 | mode) << 16
                dst.writestr(zi, payload)
                written += 1

    with zipfile.ZipFile(out) as check:
        if check.testzip() is not None:
            raise SystemExit("output zip is corrupt")
        if check.read(member)[GATE_OFFSET:GATE_OFFSET + len(PATCHED)] != PATCHED:
            raise SystemExit("verification failed: gate bytes differ")

    receipt = {
        "ipa": str(ipa),
        "ipa_sha256": sha256(ipa.read_bytes()),
        "out": str(out),
        "out_sha256": sha256(out.read_bytes()),
        "bytes": out.stat().st_size,
        "app": app,
        "binary": member,
        "binary_sha256_before": sha256(binary),
        "binary_sha256_after": sha256(patched),
        "gate_offset": GATE_OFFSET,
        "gate_bytes": len(PATCHED),
        "gate_patched": PATCHED.hex(),
        "already_patched": already,
        "signed_ad_hoc": bool(args.rcodesign),
        "entries": written,
    }
    out.with_suffix(".bile.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
