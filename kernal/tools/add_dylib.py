#!/usr/bin/env python3
"""Add an LC_LOAD_DYLIB to a thin 64-bit Mach-O without moving a byte.

The command is written into the header slack between the end of the load
commands and the first section, so every segment/section offset in the image
stays exactly where it was. Shifting bytes there would invalidate the entry
point and the embedded code signature, which is a launch-time crash.

    python kernal/tools/add_dylib.py <macho> <dylib-path> [--out file]
                                     [--strong] [--check]
"""

from __future__ import annotations

import argparse
import pathlib
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_LOAD_DYLIB = 0x0C
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_CODE_SIGNATURE = 0x1D
LC_SEGMENT_64 = 0x19


def _align8(n: int) -> int:
    return (n + 7) & ~7


def _walk(data: bytes):
    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        yield off, cmd, size
        off += size


def _layout(data: bytes) -> list[tuple[str, int, int]]:
    """Every file offset the kernel will trust, for before/after comparison."""
    out: list[tuple[str, int, int]] = []
    for off, cmd, size in _walk(data):
        if cmd != LC_SEGMENT_64:
            continue
        segname = data[off + 8 : off + 24].split(b"\x00", 1)[0].decode("ascii", "replace")
        fileoff, filesize = struct.unpack_from("<QQ", data, off + 40)
        out.append((f"seg:{segname}", fileoff, filesize))
        nsects = struct.unpack_from("<I", data, off + 64)[0]
        sect = off + 72
        for _ in range(nsects):
            name = data[sect : sect + 16].split(b"\x00", 1)[0].decode("ascii", "replace")
            s_size = struct.unpack_from("<Q", data, sect + 40)[0]
            s_off = struct.unpack_from("<I", data, sect + 48)[0]
            if s_off:
                out.append((f"sect:{segname},{name}", s_off, s_size))
            sect += 80
    return out


def _first_section_offset(data: bytes) -> int | None:
    best = None
    for off, cmd, size in _walk(data):
        if cmd != LC_SEGMENT_64:
            continue
        nsects = struct.unpack_from("<I", data, off + 64)[0]
        sect = off + 72
        for _ in range(nsects):
            fileoff = struct.unpack_from("<I", data, sect + 48)[0]
            if fileoff and (best is None or fileoff < best):
                best = fileoff
            sect += 80
    return best


def list_dylibs(data: bytes) -> list[str]:
    out: list[str] = []
    for off, cmd, size in _walk(data):
        if cmd == LC_LOAD_DYLIB or cmd == LC_LOAD_WEAK_DYLIB:
            name_off = struct.unpack_from("<I", data, off + 8)[0]
            raw = data[off + name_off : off + size].split(b"\x00", 1)[0]
            out.append(raw.decode("utf-8", "replace"))
    return out


def append_dylib(data: bytes, path: str, strong: bool = False) -> bytes:
    if len(data) < 32 or struct.unpack_from("<I", data, 0)[0] != MH_MAGIC_64:
        raise ValueError("not a thin 64-bit Mach-O")

    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    end = 32 + sizeofcmds
    total = len(data)

    payload = path.encode("utf-8") + b"\x00"
    cmdsize = _align8(24 + len(payload))
    command = struct.pack(
        "<IIIIII",
        LC_LOAD_DYLIB if strong else LC_LOAD_WEAK_DYLIB,
        cmdsize,
        24,
        2,          # timestamp
        0x10000,    # current version 1.0.0
        0x10000,    # compatibility version 1.0.0
    )
    command += payload.ljust(cmdsize - 24, b"\x00")

    first_section = _first_section_offset(data)
    if first_section is None:
        raise ValueError("no section offsets; refusing to guess header slack")
    if end + cmdsize > min(first_section, total):
        raise ValueError(
            f"no room: commands end at 0x{end:x}, first section at 0x{first_section:x}, "
            f"need {cmdsize} bytes"
        )

    out = bytearray(data)
    out[end : end + cmdsize] = command
    struct.pack_into("<II", out, 16, ncmds + 1, sizeofcmds + cmdsize)
    return bytes(out)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("macho")
    ap.add_argument("dylib")
    ap.add_argument("--out", default=None)
    ap.add_argument("--strong", action="store_true", help="load eagerly (default: weak)")
    ap.add_argument("--check", action="store_true", help="verify only, write nothing")
    args = ap.parse_args(argv)

    src = pathlib.Path(args.macho)
    data = src.read_bytes()
    before = list_dylibs(data)
    if args.dylib in before:
        print(f"already present: {args.dylib}")
        return 0

    patched = append_dylib(data, args.dylib, strong=args.strong)
    after = list_dylibs(patched)

    if len(patched) != len(data):
        raise SystemExit(f"size changed: {len(data)} -> {len(patched)}")
    layout_before = _layout(data)
    layout_after = _layout(patched)
    if layout_before != layout_after:
        differ = [a for a, b in zip(layout_before, layout_after) if a != b]
        raise SystemExit(f"layout moved: {differ[:3]}")
    if after[:-1] != before:
        raise SystemExit("existing dylibs changed order")

    print(f"{src.name}: {len(before)} dylibs -> {len(after)}")
    print(f"  appended: {args.dylib}")
    print(f"  size unchanged: {len(patched)} bytes, {len(layout_after)} offsets identical")
    if args.check:
        return 0

    out = pathlib.Path(args.out) if args.out else src
    out.write_bytes(patched)
    print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
