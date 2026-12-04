#!/usr/bin/env python3
"""Inject libKernalCompatUI.dylib into a KERNAL client IPA.

Adds the dylib under Payload/<app>/Frameworks/ and appends a weak
LC_LOAD_DYLIB to KernalMenu so the menu loads it. The menu is re-signed
ad-hoc afterwards: writing the load command inside the header slack leaves
every code offset in place, but the old signature no longer covers the
bytes. Every other entry is copied unchanged, so the keygen / integrity /
player-key patches already applied to the IPA survive.

    python kernal/tools/inject_compat_ui.py \
        --ipa kernal/out/KERNAL_..._LIVEAPI_UNSIGNED.ipa \
        --dylib kernal/artifacts/libKernalCompatUI.dylib \
        --rcodesign tools/rcodesign/.../rcodesign.exe \
        --out kernal/out/KERNAL_..._COMPAT_UNSIGNED.ipa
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

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from add_dylib import append_dylib, list_dylibs  # noqa: E402

MENU_MEMBER = "Frameworks/KernalMenu.framework/KernalMenu"
DYLIB_NAME = "libKernalCompatUI.dylib"
LOAD_PATH = f"@executable_path/Frameworks/{DYLIB_NAME}"
MH_MAGIC_64 = 0xFEEDFACF
CPU_TYPE_ARM64 = 0x0100000C
LC_SEGMENT_64 = 0x19
LC_CODE_SIGNATURE = 0x1D


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def layout(data: bytes) -> list[tuple[str, int, int]]:
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    out: list[tuple[str, int, int]] = []
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == LC_SEGMENT_64:
            name = data[off + 8 : off + 24].split(b"\x00", 1)[0].decode("ascii", "replace")
            fileoff, filesize = struct.unpack_from("<QQ", data, off + 40)
            out.append((f"seg:{name}", fileoff, filesize))
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            sect = off + 72
            for _ in range(nsects):
                sname = data[sect : sect + 16].split(b"\x00", 1)[0].decode("ascii", "replace")
                s_size = struct.unpack_from("<Q", data, sect + 40)[0]
                s_off = struct.unpack_from("<I", data, sect + 48)[0]
                if s_off:
                    out.append((f"sect:{name},{sname}", s_off, s_size))
                sect += 80
        off += size
    return out


def signature_range(data: bytes) -> tuple[int, int] | None:
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == LC_CODE_SIGNATURE:
            dataoff, datasize = struct.unpack_from("<II", data, off + 8)
            return dataoff, datasize
        off += size
    return None


def sign_ad_hoc(rcodesign: pathlib.Path, path: pathlib.Path, identifier: str) -> None:
    r = subprocess.run(
        [str(rcodesign), "sign", "--binary-identifier", identifier, str(path)],
        capture_output=True,
        text=True,
    )
    if r.returncode != 0:
        raise SystemExit(f"rcodesign failed on {path}:\n{r.stdout}\n{r.stderr}")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--dylib", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--rcodesign", default=None, help="ad-hoc sign the patched binaries")
    ap.add_argument("--keep-signature", action="store_true",
                    help="keep an existing _CodeSignature entry for the app")
    args = ap.parse_args(argv)

    ipa = pathlib.Path(args.ipa)
    dylib = pathlib.Path(args.dylib).read_bytes()
    if len(dylib) < 32 or struct.unpack_from("<I", dylib, 0)[0] != MH_MAGIC_64:
        raise SystemExit("dylib is not a thin 64-bit Mach-O")
    if struct.unpack_from("<I", dylib, 4)[0] != CPU_TYPE_ARM64:
        raise SystemExit("dylib is not arm64")

    with zipfile.ZipFile(ipa) as z:
        names = z.namelist()
        apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2})
        apps = [a for a in apps if a.endswith(".app")]
        if len(apps) != 1:
            raise SystemExit(f"expected one app, found {apps}")
        app = apps[0]
        menu_member = f"Payload/{app}/{MENU_MEMBER}"
        dylib_member = f"Payload/{app}/Frameworks/{DYLIB_NAME}"
        if menu_member not in names:
            raise SystemExit(f"menu not found: {menu_member}")
        if dylib_member in names:
            raise SystemExit(f"dylib already present: {dylib_member}")

        menu = z.read(menu_member)
        if LOAD_PATH in list_dylibs(menu):
            raise SystemExit("menu already loads the dylib")
        patched_menu = append_dylib(menu, LOAD_PATH)
        if len(patched_menu) != len(menu):
            raise SystemExit("menu size changed; refusing to ship a moved image")
        if layout(patched_menu) != layout(menu):
            raise SystemExit("menu layout changed; refusing to ship a moved image")

        with tempfile.TemporaryDirectory() as td:
            if args.rcodesign:
                work = pathlib.Path(td)
                menu_path = work / "KernalMenu"
                dylib_path = work / DYLIB_NAME
                menu_path.write_bytes(patched_menu)
                dylib_path.write_bytes(dylib)
                sign_ad_hoc(pathlib.Path(args.rcodesign), menu_path, "org.kernal.ui.AccountMenu")
                sign_ad_hoc(pathlib.Path(args.rcodesign), dylib_path, "com.jvztxn.kernal.compatui")
                patched_menu = menu_path.read_bytes()
                dylib = dylib_path.read_bytes()

                if LOAD_PATH not in list_dylibs(patched_menu):
                    raise SystemExit("signed menu lost the load command")
                sig = signature_range(patched_menu)
                if not sig or sig[0] + sig[1] > len(patched_menu):
                    raise SystemExit("signed menu has no valid signature range")
                # Every segment start must stay put; only __LINKEDIT may resize.
                before = [e for e in layout(menu) if e[0] != "seg:__LINKEDIT"]
                after = [e for e in layout(patched_menu) if e[0] != "seg:__LINKEDIT"]
                if before != after:
                    raise SystemExit("sign step moved a segment or section")
                text = next(e for e in layout(menu) if e[0] == "seg:__TEXT")
                first = min(off for tag, off, _ in layout(menu) if off)
                if patched_menu[first : text[1] + text[2]] != menu[first : text[1] + text[2]]:
                    raise SystemExit("sign step rewrote code bytes")




        out = pathlib.Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        if out.exists():
            out.unlink()

        written = 0
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as dst:
            for info in z.infolist():
                if info.filename in ("Payload/", f"Payload/{app}/"):
                    continue
                if not args.keep_signature and "/_CodeSignature/" in info.filename:
                    continue
                if info.filename == menu_member:
                    payload = patched_menu
                else:
                    payload = z.read(info.filename)
                zi = zipfile.ZipInfo(info.filename, date_time=(2026, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                mode = 0o755 if (info.external_attr >> 16) & 0o111 else 0o644
                zi.external_attr = (0o100000 | mode) << 16
                dst.writestr(zi, payload)
                written += 1
                if info.filename == menu_member:
                    zi = zipfile.ZipInfo(dylib_member, date_time=(2026, 1, 1, 0, 0, 0))
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zi.external_attr = (0o100000 | 0o755) << 16
                    dst.writestr(zi, dylib)
                    written += 1

    with zipfile.ZipFile(out) as check:
        check_menu = check.read(menu_member)
        loads = list_dylibs(check_menu)
        if LOAD_PATH not in loads:
            raise SystemExit("verification failed: load command missing")
        if check.read(dylib_member) != dylib:
            raise SystemExit("verification failed: dylib bytes differ")

    text_seg = next(e for e in layout(menu) if e[0] == "seg:__TEXT")
    text_start = min(off for tag, off, _ in layout(menu) if off)
    t0, t1 = text_start, text_seg[1] + text_seg[2]
    receipt = {
        "ipa": str(ipa),
        "ipa_sha256": sha256(ipa.read_bytes()),
        "out": str(out),
        "out_sha256": sha256(out.read_bytes()),
        "bytes": out.stat().st_size,
        "app": app,
        "menu": menu_member,
        "menu_sha256_before": sha256(menu),
        "menu_sha256_after": sha256(patched_menu),
        "menu_bytes_before": len(menu),
        "menu_bytes_after": len(patched_menu),
        "menu_code_bytes_unchanged": patched_menu[t0:t1] == menu[t0:t1],

        "dylib": dylib_member,
        "dylib_sha256": sha256(dylib),
        "dylib_bytes": len(dylib),
        "load_path": LOAD_PATH,
        "signed_ad_hoc": bool(args.rcodesign),
        "entries": written,
    }
    out.with_suffix(".inject.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
