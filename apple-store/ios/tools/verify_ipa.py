"""Verify a packaged MATRIX IOS IPA against its own seal.

    python tools/verify_ipa.py ../../MATRIX-IOS.ipa

Checks the Ed25519 manifest signature with the compiled-in integrity key, the
__TEXT,__text digest of the Mach-O, every resource digest, the license key the
manifest hands out, the launch intro, and that no server host survives in the
binary. Exits non-zero on the first class of failure it finds.
"""

from __future__ import annotations

import base64
import hashlib
import io
import json
import plistlib
import struct
import sys
import zipfile
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric import ed25519

ROOT = Path(__file__).resolve().parents[1]
INTEGRITY_KEY = bytes([
    0x84, 0x43, 0xC6, 0xC8, 0x19, 0x21, 0xDC, 0x7B, 0x29, 0xA7, 0x28, 0xA4,
    0x98, 0x6C, 0x25, 0x8C, 0xB6, 0x87, 0x97, 0xD1, 0xCC, 0x16, 0xCE, 0xD1,
    0x80, 0xA1, 0x02, 0xE9, 0x44, 0xAC, 0x40, 0xD1,
])
FORBIDDEN = [b"burgoajustin", b"workers.dev", b"siambhau69"]
MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19


def text_digest(data: bytes) -> str:
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        raise SystemExit(f"unexpected Mach-O magic {magic:#x}")
    ncmds = struct.unpack_from("<I", data, 16)[0]
    cursor = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, cursor)
        if cmd == LC_SEGMENT_64:
            segname = data[cursor + 8:cursor + 24].split(b"\x00", 1)[0].decode()
            nsects = struct.unpack_from("<I", data, cursor + 64)[0]
            section_cursor = cursor + 72
            for _ in range(nsects):
                sectname = data[section_cursor:section_cursor + 16].split(b"\x00", 1)[0].decode()
                size = struct.unpack_from("<Q", data, section_cursor + 40)[0]
                offset = struct.unpack_from("<I", data, section_cursor + 48)[0]
                if segname == "__TEXT" and sectname == "__text":
                    return hashlib.sha256(data[offset:offset + size]).hexdigest()
                section_cursor += 80
        cursor += cmdsize
    raise SystemExit("no __TEXT,__text")


def main(argv: list[str]) -> int:
    ipa = Path(argv[0] if argv else ROOT.parents[3] / "MATRIX-IOS.ipa")
    if not ipa.exists():
        raise SystemExit(f"missing {ipa}")
    print(f"ipa   {ipa}  ({ipa.stat().st_size:,} bytes)")

    archive = zipfile.ZipFile(io.BytesIO(ipa.read_bytes()))
    names = archive.namelist()
    bundle_dirs = {
        "/".join(name.split("/")[:2])
        for name in names
        if name.count("/") >= 2 and name.split("/")[1].endswith(".app")
    }
    if not bundle_dirs:
        raise SystemExit("no .app payload")
    app = sorted(bundle_dirs)[0]
    print(f"app   {app}")

    def read(relative: str) -> bytes:
        return archive.read(f"{app}/{relative}")

    info = plistlib.loads(read("Info.plist"))
    print(f"bundle {info.get('CFBundleIdentifier')}  {info.get('CFBundleShortVersionString')}({info.get('CFBundleVersion')})")

    failures: list[str] = []

    manifest_bytes = read("IntegrityManifest.json")
    signature = base64.b64decode(read("IntegrityManifest.sig").decode().strip())
    try:
        ed25519.Ed25519PublicKey.from_public_bytes(INTEGRITY_KEY).verify(signature, manifest_bytes)
    except Exception:
        failures.append("manifest signature does not verify with the compiled key")
    manifest = json.loads(manifest_bytes)

    expected_text = manifest.get("text", "")
    exe = info.get("CFBundleExecutable") or "Nexium"
    live_text = text_digest(read(exe))
    if live_text != expected_text:
        failures.append(f"text digest mismatch ({live_text[:12]} != {expected_text[:12]})")
    print(f"text  {live_text[:16]}…  match={live_text == expected_text}")

    resources = manifest.get("resources", {})
    for relative, expected in resources.items():
        try:
            actual = hashlib.sha256(read(relative)).hexdigest()
        except KeyError:
            failures.append(f"missing resource {relative}")
            continue
        if actual != expected:
            failures.append(f"resource drift {relative}")
    print(f"files {len(resources)} checked")

    keys = manifest.get("keys") or {}
    wanted = (ROOT / "tools" / "license_public.key").read_text(encoding="utf-8").strip()
    if keys.get("license") != wanted:
        failures.append("manifest license key is not the repo key")
    if keys.get("integrity") != base64.b64encode(INTEGRITY_KEY).decode():
        failures.append("manifest integrity key does not match the compiled key")
    if manifest.get("bundle") != info.get("CFBundleIdentifier"):
        failures.append("manifest bundle id mismatch")
    print(f"keys  license={'ok' if keys.get('license') == wanted else 'bad'}  integrity={'ok' if keys.get('integrity') == base64.b64encode(INTEGRITY_KEY).decode() else 'bad'}")

    if "Intro.mp4" not in resources:
        failures.append("launch intro is not sealed into the bundle")

    if "Info.plist" in resources:
        failures.append("Info.plist must not be sealed (installers rewrite it)")

    if not any(name.startswith(f"{app}/Metadata.appintents/") for name in names):
        failures.append("App Intents metadata missing")

    binary = read(exe)
    for needle in FORBIDDEN:
        if needle in binary:
            failures.append(f"binary still contains {needle.decode()}")

    if failures:
        print("\nFAILED")
        for item in failures:
            print(f"  - {item}")
        return 1

    print("\nseal ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
