#!/usr/bin/env python3
"""Replace the injected libKernalCompatUI.dylib inside a KERNAL IPA.

The menu already carries the weak LC_LOAD_DYLIB added by
inject_compat_ui.py; this tool swaps only the dylib payload and leaves every
other entry byte-identical. Use it after a compat-UI rebuild when the rest of
the patch chain did not change.

    python kernal/tools/replace_compat_ui.py \
        --ipa kernal/out/KERNAL_..._COMPAT_UNSIGNED.ipa \
        --dylib build/libKernalCompatUI.dylib \
        --out kernal/out/KERNAL_..._COMPAT_UNSIGNED.ipa \
        --rcodesign tools/rcodesign/.../rcodesign.exe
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

DYLIB_MEMBER = "Payload/Documentos.app/Frameworks/libKernalCompatUI.dylib"
LOAD_PATH = "@executable_path/Frameworks/libKernalCompatUI.dylib"
MH_MAGIC_64 = 0xFEEDFACF
CPU_TYPE_ARM64 = 0x0100000C
LC_LOAD_DYLIB = 0x0C
LC_LOAD_WEAK_DYLIB = 0x80000018


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_commands(data: bytes):
    count = struct.unpack_from("<I", data, 16)[0]
    offset = 32
    for _ in range(count):
        cmd, size = struct.unpack_from("<II", data, offset)
        yield cmd, offset, size
        offset += size


def loads_dylib(menu: bytes, path: str) -> bool:
    for cmd, offset, size in load_commands(menu):
        if cmd not in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            continue
        nameoff = struct.unpack_from("<I", menu, offset + 8)[0]
        name = menu[offset + nameoff:offset + size].split(b"\0")[0].decode("utf-8", "replace")
        if name == path:
            return True
    return False


def sign_ad_hoc(rcodesign: pathlib.Path, path: pathlib.Path) -> None:
    result = subprocess.run(
        [str(rcodesign), "sign", "--binary-identifier", "com.jvztxn.kernal.compatui", str(path)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise SystemExit(f"rcodesign failed on {path}:\n{result.stdout}\n{result.stderr}")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipa", required=True)
    parser.add_argument("--dylib", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--rcodesign", default=None)
    args = parser.parse_args(argv)

    ipa = pathlib.Path(args.ipa)
    dylib = pathlib.Path(args.dylib).read_bytes()
    if len(dylib) < 32 or struct.unpack_from("<I", dylib, 0)[0] != MH_MAGIC_64:
        raise SystemExit("dylib is not a thin 64-bit Mach-O")
    if struct.unpack_from("<I", dylib, 4)[0] != CPU_TYPE_ARM64:
        raise SystemExit("dylib is not arm64")
    if b"_dyld_get_image_vmaddr_slide" in dylib:
        raise SystemExit("dylib still double-adds the dyld slide")

    with zipfile.ZipFile(ipa) as source:
        names = source.namelist()
        if DYLIB_MEMBER not in names:
            raise SystemExit(f"dylib not present: {DYLIB_MEMBER}")
        menu_member = "Payload/Documentos.app/Frameworks/KernalMenu.framework/KernalMenu"
        menu = source.read(menu_member)
        if not loads_dylib(menu, LOAD_PATH):
            raise SystemExit("menu does not load the compat dylib")

        previous = source.read(DYLIB_MEMBER)
        with tempfile.TemporaryDirectory() as temporary:
            if args.rcodesign:
                path = pathlib.Path(temporary) / "libKernalCompatUI.dylib"
                path.write_bytes(dylib)
                sign_ad_hoc(pathlib.Path(args.rcodesign), path)
                dylib = path.read_bytes()

        out = pathlib.Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        if out.exists():
            out.unlink()
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as target:
            for info in source.infolist():
                if info.filename in ("Payload/", "Payload/Documentos.app/"):
                    continue
                payload = dylib if info.filename == DYLIB_MEMBER else source.read(info.filename)
                entry = zipfile.ZipInfo(info.filename, date_time=(2026, 1, 1, 0, 0, 0))
                entry.compress_type = zipfile.ZIP_DEFLATED
                mode = 0o755 if (info.external_attr >> 16) & 0o111 else 0o644
                entry.external_attr = (0o100000 | mode) << 16
                target.writestr(entry, payload)

    with zipfile.ZipFile(out) as check:
        if check.testzip() is not None:
            raise SystemExit("output zip is corrupt")
        if check.read(DYLIB_MEMBER) != dylib:
            raise SystemExit("output dylib differs")

    receipt = {
        "ipa": str(ipa),
        "ipa_sha256": sha256(ipa.read_bytes()),
        "out": str(out),
        "out_sha256": sha256(out.read_bytes()),
        "bytes": out.stat().st_size,
        "entries": len(zipfile.ZipFile(out).namelist()),
        "dylib": DYLIB_MEMBER,
        "dylib_sha256_before": sha256(previous),
        "dylib_sha256_after": sha256(dylib),
        "dylib_bytes": len(dylib),
        "signed_ad_hoc": bool(args.rcodesign),
    }
    out.with_suffix(".replace.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
