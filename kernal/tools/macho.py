#!/usr/bin/env python3
"""Minimal Mach-O reader: header, segments, sections, dylibs, signature, fat slices."""
from __future__ import annotations

import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path

MH_MAGIC = 0xFEEDFACE
MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF

MH_EXECUTE = 0x2
MH_DYLIB = 0x6
MH_BUNDLE = 0x8
MH_OBJECT = 0x1
MH_DYLINKER = 0x7

LC_SEGMENT = 0x1
LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
LC_ID_DYLIB = 0xD
LC_CODE_SIGNATURE = 0x1D
LC_ENCRYPTION_INFO = 0x21
LC_ENCRYPTION_INFO_64 = 0x2C
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_REEXPORT_DYLIB = 0x8000001F
LC_MAIN = 0x80000028
LC_DYLD_INFO = 0x22
LC_DYLD_INFO_ONLY = 0x80000022

FILE_TYPES = {1: "object", 2: "execute", 6: "dylib", 8: "bundle", 9: "dylib_stub", 11: "kext"}


@dataclass
class Section:
    sectname: str
    segname: str
    addr: int
    size: int
    offset: int
    flags: int


@dataclass
class Segment:
    name: str
    vmaddr: int
    vmsize: int
    fileoff: int
    filesize: int
    maxprot: int
    initprot: int
    nsects: int
    sections: list[Section] = field(default_factory=list)


@dataclass
class MachO:
    path: Path
    offset: int
    bits: int
    cputype: int
    cpusubtype: int
    filetype: int
    ncmds: int
    sizeofcmds: int
    flags: int
    segments: list[Segment] = field(default_factory=list)
    dylibs: list[tuple[str, int]] = field(default_factory=list)
    signature: tuple[int, int] | None = None
    crypt: tuple[int, int, int] | None = None
    entry: int | None = None

    @property
    def arch(self) -> str:
        return {0x0100000C: "arm64", 0x01000007: "x86_64", 12: "arm", 7: "i386"}.get(self.cputype, hex(self.cputype))


def slices(data: bytes) -> list[tuple[int, int]]:
    if len(data) < 8:
        return [(0, len(data))]
    magic = struct.unpack_from(">I", data, 0)[0]
    if magic in (FAT_MAGIC, FAT_MAGIC_64):
        count = struct.unpack_from(">I", data, 4)[0]
        wide = magic == FAT_MAGIC_64
        out = []
        for i in range(count):
            if wide:
                _, _, off, size, _ = struct.unpack_from(">iiQQI", data, 8 + i * 32)
            else:
                _, _, off, size, _ = struct.unpack_from(">iiIII", data, 8 + i * 20)
            out.append((off, size))
        return out
    return [(0, len(data))]


def cstr(data: bytes, off: int, limit: int = 4096) -> str:
    end = data.index(b"\0", off) if b"\0" in data[off:off + limit] else off
    return data[off:end].decode("utf-8", "replace")


def parse(path: Path, offset: int, size: int, data: bytes) -> MachO:
    magic = struct.unpack_from("<I", data, offset)[0]
    if magic not in (MH_MAGIC, MH_MAGIC_64):
        raise ValueError(f"not Mach-O at {offset:#x}: {magic:#x}")
    bits = 64 if magic == MH_MAGIC_64 else 32
    cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags = struct.unpack_from("<iiIIII", data, offset + 4)
    m = MachO(path, offset, bits, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags)
    p = offset + (32 if bits == 64 else 28)
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, p)
        base = p + 8
        if cmd in (LC_SEGMENT, LC_SEGMENT_64):
            wide = cmd == LC_SEGMENT_64
            if wide:
                name = cstr(data, base, 16)
                vmaddr, vmsize, fileoff, filesize, maxprot, initprot, nsects, _ = struct.unpack_from("<QQQQIIII", data, base + 16)
                sp = base + 64
            else:
                name = cstr(data, base, 16)
                vmaddr, vmsize, fileoff, filesize, maxprot, initprot, nsects, _ = struct.unpack_from("<IIIIIIII", data, base + 16)
                sp = base + 56
            seg = Segment(name, vmaddr, vmsize, fileoff, filesize, maxprot, initprot, nsects)
            for _s in range(nsects):
                if wide:
                    sectname = cstr(data, sp, 16)
                    segname = cstr(data, sp + 16, 16)
                    addr, sz, off, _align, _reloff, _nreloc, fl, _r1, _r2, _r3 = struct.unpack_from("<QQIIIIIIII", data, sp + 32)
                    sp += 80
                else:
                    sectname = cstr(data, sp, 16)
                    segname = cstr(data, sp + 16, 16)
                    addr, sz, off, _align, _reloff, _nreloc, fl, _r1, _r2 = struct.unpack_from("<IIIIIIIII", data, sp + 32)
                    sp += 68
                seg.sections.append(Section(sectname, segname, addr, sz, off, fl))
            m.segments.append(seg)
        elif cmd in (LC_LOAD_DYLIB, LC_ID_DYLIB, LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB):
            nameoff = struct.unpack_from("<I", data, base)[0]
            m.dylibs.append((cstr(data, base + nameoff), cmd))
        elif cmd == LC_CODE_SIGNATURE:
            dataoff, datasize = struct.unpack_from("<II", data, base)
            m.signature = (dataoff, datasize)
        elif cmd in (LC_ENCRYPTION_INFO, LC_ENCRYPTION_INFO_64):
            cryptoff, cryptsize, cryptid = struct.unpack_from("<III", data, base)
            m.crypt = (cryptoff, cryptsize, cryptid)
        elif cmd == LC_MAIN:
            entryoff, _stack = struct.unpack_from("<QQ", data, base)
            m.entry = entryoff
        p += cmdsize
    return m


def describe(path: str) -> list[MachO]:
    data = Path(path).read_bytes()
    out = []
    for offset, size in slices(data):
        out.append(parse(Path(path), offset, size, data))
    return out


def main(argv: list[str]) -> int:
    for arg in argv[1:]:
        print(f"\n== {arg}")
        try:
            for m in describe(arg):
                print(f"  slice @{m.offset:#x} {m.arch} {FILE_TYPES.get(m.filetype, m.filetype)} bits={m.bits} cmds={m.ncmds}")
                for seg in m.segments:
                    print(f"    seg {seg.name:<10} vm={seg.vmaddr:#x}+{seg.vmsize:#x} file={seg.fileoff:#x}+{seg.filesize:#x} prot={seg.initprot}")
                    for s in seg.sections:
                        if s.size:
                            print(f"      {s.segname},{s.sectname:<16} addr={s.addr:#x} size={s.size:#x} off={s.offset:#x} flags={s.flags:#x}")
                for name, cmd in m.dylibs:
                    kind = "ID" if cmd == LC_ID_DYLIB else "LOAD"
                    print(f"    dylib[{kind}] {name}")
                if m.signature:
                    print(f"    codesig off={m.signature[0]:#x} size={m.signature[1]:#x}")
                if m.crypt:
                    print(f"    crypt off={m.crypt[0]:#x} size={m.crypt[1]:#x} id={m.crypt[2]}")
                if m.entry is not None:
                    print(f"    entryoff={m.entry:#x}")
        except Exception as exc:  # noqa: BLE001
            print(f"  error: {exc}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
