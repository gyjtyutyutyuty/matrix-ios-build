#!/usr/bin/env python3
"""Neutralise the KERNAL Keygen gate inside libFFAssets.dylib.

The shipped dylib redirects two ApiClient methods to the mini-linked Keygen
payload with a single branch instruction:

    0x5530  -[ApiClient loginWithKey:completion:]  ->  b 0x4e96b4
    0x64bc  -[ApiClient restoreSession]            ->  b 0x4e99a8

Both targets are overwritten here:

    login   : invoke the caller's completion block with success=YES, no message
    restore : return YES
    error UI: plain return

The caller at 0xf488 only reads (success, message); the response object is
never touched, so a nil response is safe.

Usage:
    python kernal/tools/patch_nokey.py <base.ipa> <out.ipa> [--config ...]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from macho import describe  # noqa: E402
from build_ipa import write_ipa  # noqa: E402

# va -> (expected branch target, label)
HOOKS = {
    0x5530: (0x4E96B4, "loginWithKey:completion:"),
    0x64BC: (0x4E99A8, "restoreSession"),
}

LOGIN_STUB = [
    0xAA0303E0,  # mov x0, x3          ; completion block
    0x52800021,  # mov w1, #1          ; YES
    0xAA1F03E2,  # mov x2, xzr         ; no message
    0xAA1F03E3,  # mov x3, xzr         ; no response
    0xF9400808,  # ldr x8, [x0, #0x10] ; block->invoke
    0xD63F0100,  # blr x8
    0xD65F03C0,  # ret
]

RESTORE_STUB = [
    0x52800020,  # mov w0, #1
    0xD65F03C0,  # ret
]

ERROR_STUB = [
    0xD65F03C0,  # ret
]

PATCHES = {
    0x4E96B4: ("FFKeygenLoginWithKey", LOGIN_STUB),
    0x4E99A8: ("FFKeygenRestoreSession", RESTORE_STUB),
    0x4E99C8: ("FFKeygenShowError", ERROR_STUB),
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def branch_target(word: int, pc: int) -> int:
    if (word & 0xFC000000) != 0x14000000:
        raise ValueError(f"{pc:#x} is not a B instruction ({word:#010x})")
    imm = word & 0x03FFFFFF
    if imm & 0x02000000:
        imm -= 0x04000000
    return pc + (imm << 2)


def vm_to_file(m, va: int) -> int:
    for seg in m.segments:
        if seg.filesize and seg.vmaddr <= va < seg.vmaddr + seg.filesize:
            return seg.fileoff + (va - seg.vmaddr)
    raise ValueError(f"va {va:#x} not file-backed")


def patch_dylib(data: bytes) -> tuple[bytes, list[dict]]:
    path = Path("libFFAssets.dylib")
    m = describe_bytes(path, data)
    out = bytearray(data)
    report = []

    for va, (target, label) in HOOKS.items():
        off = vm_to_file(m, va)
        word = struct.unpack_from("<I", data, off)[0]
        got = branch_target(word, va)
        if got != target:
            raise SystemExit(f"hook {label} at {va:#x} points to {got:#x}, expected {target:#x}; build layout changed")

    for va, (name, stub) in PATCHES.items():
        off = vm_to_file(m, va)
        before = data[off:off + len(stub) * 4]
        struct.pack_into("<%dI" % len(stub), out, off, *stub)
        report.append({
            "function": name,
            "va": hex(va),
            "file_offset": hex(off),
            "before_sha256": hashlib.sha256(before).hexdigest()[:16],
            "after_sha256": hashlib.sha256(bytes(out[off:off + len(stub) * 4])).hexdigest()[:16],
            "bytes": len(stub) * 4,
        })

    return bytes(out), report


def describe_bytes(path: Path, data: bytes):
    import tempfile
    with tempfile.NamedTemporaryFile(suffix=".dylib", delete=False) as fh:
        fh.write(data)
        tmp = Path(fh.name)
    try:
        return describe(tmp)[0]
    finally:
        tmp.unlink(missing_ok=True)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("base")
    ap.add_argument("out")
    args = ap.parse_args(argv[1:])

    base, out = Path(args.base), Path(args.out)
    with zipfile.ZipFile(base) as z:
        names = z.namelist()
        files = {n: z.read(n) for n in names if not n.endswith("/")}
        modes = {i.filename: (i.external_attr >> 16) or 0o100644 for i in z.infolist() if not i.is_dir()}

    apps = sorted({n.split("/")[1] for n in files if n.startswith("Payload/") and n.count("/") > 1})
    if len(apps) != 1:
        raise SystemExit(f"expected one .app, saw {apps}")
    app = f"Payload/{apps[0]}"

    target = f"{app}/Frameworks/libFFAssets.dylib"
    if target not in files:
        raise SystemExit(f"missing {target}")

    patched, report = patch_dylib(files[target])
    print(f"dylib   {target}")
    print(f"sha256  {sha256(files[target])} -> {sha256(patched)}")
    files[target] = patched

    removed = 0
    for name in list(files):
        if "/_CodeSignature/" in name or name.endswith(".signature"):
            del files[name]
            removed += 1
    print(f"strip   {removed} signature artifacts")

    write_ipa(out, files, modes)
    receipt = {
        "status": "NOKEY_BUILT_UNSIGNED",
        "base": str(base),
        "output": str(out),
        "sha256": sha256(out.read_bytes()),
        "bytes": out.stat().st_size,
        "dylib_sha256": sha256(patched),
        "patches": report,
        "hook_check": {hex(va): hex(t) for va, (t, _) in HOOKS.items()},
    }
    receipt_path = out.with_suffix(".receipt.json")
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")

    for p in report:
        print(f"patch   {p['function']:<26} @ {p['va']} ({p['bytes']} bytes)")
    print(f"\nwrote   {out} ({out.stat().st_size} bytes)")
    print(f"sha256  {receipt['sha256']}")
    print(f"receipt {receipt_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
