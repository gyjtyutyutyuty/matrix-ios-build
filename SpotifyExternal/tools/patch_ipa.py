#!/usr/bin/env python3
"""Patch the audit findings into an existing (unsigned) IPA.

Two changes that do not require a rebuild:

  1. Add a zero-size `__RESTRICT,__restrict` segment. dyld refuses
     DYLD_INSERT_LIBRARIES for a main executable that carries it. The load
     command is written into the existing header slack, so no file offset in
     the image moves.
  2. Stop exposing the app's Documents directory to Files.app and drop the
     background-audio mode. Both widen what another process can reach.

The binary must be unsigned: a signed image would need re-signing after the
load-command edit. The IPA produced here is unsigned by design and is signed by
the sideloader on install.

Usage:
    python tools/patch_ipa.py in.ipa out.ipa
"""

from __future__ import annotations

import argparse
import hashlib
import plistlib
import shutil
import struct
import sys
import tempfile
import zipfile
from pathlib import Path

LC_SEGMENT_64 = 0x19
RESTRICT_CMD_SIZE = 72 + 80
MH_MAGIC_64 = 0xFEEDFACF


def find_slack(data: bytes) -> tuple[int, int]:
    """Returns (load_command_end, first_section_offset) for a thin arm64 image."""
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        raise SystemExit("binary is not a thin 64-bit Mach-O")
    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    load_end = 32 + sizeofcmds

    offset = 32
    first_section = len(data)
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmdsize < 8:
            raise SystemExit("malformed load command")
        if cmd == LC_SEGMENT_64:
            nsects = struct.unpack_from("<I", data, offset + 64)[0]
            for index in range(nsects):
                section = offset + 72 + index * 80
                file_offset = struct.unpack_from("<I", data, section + 48)[0]
                if file_offset:
                    first_section = min(first_section, file_offset)
        offset += cmdsize
    return load_end, first_section


def has_restrict(data: bytes) -> bool:
    ncmds = struct.unpack_from("<I", data, 16)[0]
    offset = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmd == LC_SEGMENT_64:
            name = data[offset + 8:offset + 24].split(b"\x00")[0]
            if name == b"__RESTRICT":
                return True
        offset += cmdsize
    return False


def segment_end(data: bytes) -> int:
    """Highest vmaddr+vmsize across load commands, for a non-overlapping slot."""
    ncmds = struct.unpack_from("<I", data, 16)[0]
    offset = 32
    end = 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmd == LC_SEGMENT_64:
            vmaddr, vmsize = struct.unpack_from("<QQ", data, offset + 24)
            end = max(end, vmaddr + vmsize)
        offset += cmdsize
    return end


def add_restrict(data: bytearray) -> bool:
    if has_restrict(data):
        return False
    load_end, first_section = find_slack(bytes(data))
    if first_section - load_end < RESTRICT_CMD_SIZE:
        raise SystemExit(
            f"no header slack for the segment ({first_section - load_end} bytes free)"
        )

    # Reserve a page of VM after the last segment, with no file bytes. The
    # section itself is empty: dyld only looks for the segment name.
    vmaddr = (segment_end(bytes(data)) + 0x3FFF) & ~0x3FFF
    vmsize = 0x4000

    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    command = bytearray()
    command += struct.pack("<II", LC_SEGMENT_64, RESTRICT_CMD_SIZE)
    command += b"__RESTRICT".ljust(16, b"\x00")
    command += struct.pack("<QQQQ", vmaddr, vmsize, 0, 0)  # vmaddr, vmsize, fileoff, filesize
    command += struct.pack("<iiII", 0, 0, 1, 0)            # maxprot, initprot, nsects, flags
    command += b"__restrict".ljust(16, b"\x00")
    command += b"__RESTRICT".ljust(16, b"\x00")
    command += struct.pack("<QQIIIIIIII", vmaddr, 0, 0, 0, 0, 0, 0, 0, 0, 0)

    assert len(command) == RESTRICT_CMD_SIZE
    data[load_end:load_end + RESTRICT_CMD_SIZE] = command
    struct.pack_into("<II", data, 16, ncmds + 1, sizeofcmds + RESTRICT_CMD_SIZE)
    return True


def patch_plist(raw: bytes, panther_api: str | None = None) -> tuple[bytes, list[str]]:
    info = plistlib.loads(raw)
    changes = []
    if panther_api:
        current = info.get("PantherAPIBaseURL")
        if current != panther_api:
            info["PantherAPIBaseURL"] = panther_api
            changes.append(f"PantherAPIBaseURL {current} -> {panther_api}")
    if info.get("UIFileSharingEnabled") is not False:
        info["UIFileSharingEnabled"] = False
        changes.append("UIFileSharingEnabled=false")
    if info.get("LSSupportsOpeningDocumentsInPlace") is not False:
        info["LSSupportsOpeningDocumentsInPlace"] = False
        changes.append("LSSupportsOpeningDocumentsInPlace=false")
    if info.get("UIBackgroundModes"):
        removed = ",".join(info["UIBackgroundModes"])
        info.pop("UIBackgroundModes", None)
        changes.append(f"UIBackgroundModes removed ({removed})")
    license_url = info.get("TRYSTORE_LICENSE_API_URL")
    if isinstance(license_url, str) and license_url.rstrip("/").endswith("/api/v1/keys/validate"):
        info["TRYSTORE_LICENSE_API_URL"] = license_url.rstrip("/")[: -len("/validate")] + "/session"
        changes.append("TRYSTORE_LICENSE_API_URL -> /session")
    return plistlib.dumps(info, fmt=plistlib.FMT_BINARY), changes


def patch(ipa: Path, output: Path, panther_api: str | None = None) -> dict:
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        with zipfile.ZipFile(ipa) as archive:
            archive.extractall(root)

        apps = list((root / "Payload").glob("*.app"))
        if len(apps) != 1:
            raise SystemExit(f"expected one .app in Payload, found {len(apps)}")
        app = apps[0]
        info_path = app / "Info.plist"
        raw = info_path.read_bytes()
        binary_name = plistlib.loads(raw).get("CFBundleExecutable") or app.stem
        binary_path = app / binary_name
        if not binary_path.exists():
            raise SystemExit(f"executable not found: {binary_path}")

        data = bytearray(binary_path.read_bytes())
        added = add_restrict(data)
        binary_path.write_bytes(data)

        plist_bytes, changes = patch_plist(raw, panther_api)
        info_path.write_bytes(plist_bytes)

        output.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
            for path in sorted(root.rglob("*")):
                if path.is_file():
                    archive.write(path, path.relative_to(root).as_posix())

    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    return {
        "output": str(output),
        "bytes": output.stat().st_size,
        "sha256": digest,
        "restrict_segment_added": added,
        "plist_changes": changes,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("ipa", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument(
        "--panther-api",
        default=None,
        help="rewrite Info.plist PantherAPIBaseURL to this base URL",
    )
    args = parser.parse_args()

    if args.ipa.resolve() == args.out.resolve():
        raise SystemExit("input and output must differ")
    result = patch(args.ipa, args.out, args.panther_api)
    print(f"wrote      {result['output']}  ({result['bytes']} bytes)")
    print(f"sha256     {result['sha256']}")
    print(f"restrict   {'added' if result['restrict_segment_added'] else 'already present'}")
    for change in result["plist_changes"]:
        print(f"plist      {change}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
