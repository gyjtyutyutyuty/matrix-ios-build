#!/usr/bin/env python3
"""Annotated arm64 disassembly for ObjC Mach-O binaries.

Resolves objc_msgSend stubs to selectors, CFString objects to text and
__stubs to imported symbols so method bodies read like pseudo-ObjC.

Usage:
    python kernal/tools/objc_disasm.py <macho> <start> [end]
"""
from __future__ import annotations

import bisect
import re
import struct
import sys
from pathlib import Path

import capstone
import lief

SELREFS = (0x8C8B8, 0x2570)      # KernalMenu layout
OBJC_STUBS = (0x583A0, 0x8460)
CFSTRING = (0x78000, 0x85400)
METHNAME = (0x6A5DA, 0x74C0)

IMM = re.compile(r"#(-?0x[0-9a-fA-F]+|-?\d+)")


def decode_ptr(w: int) -> int:
    """dyld_chained_ptr_64_rebase -> virtual address."""
    target = w & 0xFFFFFFFFF
    high8 = (w >> 36) & 0xFF
    return target | (high8 << 56)


def main(argv: list[str]) -> int:
    path = Path(argv[1])
    start = int(argv[2], 0)
    end = int(argv[3], 0) if len(argv) > 3 else start + 0x400
    data = path.read_bytes()

    # selector table: stub address -> selector name
    selrefs = {}
    for off in range(SELREFS[0], SELREFS[0] + SELREFS[1], 8):
        ptr = decode_ptr(struct.unpack_from("<Q", data, off)[0])
        if METHNAME[0] <= ptr < METHNAME[0] + METHNAME[1]:
            name = data[ptr:data.index(b"\0", ptr)].decode("utf-8", "replace")
            selrefs[off] = name

    stubs = {}
    for off in range(OBJC_STUBS[0], OBJC_STUBS[0] + OBJC_STUBS[1], 16):
        try:
            ins = list(capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM).disasm(data[off:off + 8], off))
        except Exception:
            continue
        if len(ins) != 2 or ins[0].mnemonic != "adrp" or ins[1].mnemonic != "ldr":
            continue
        m = IMM.search(ins[0].op_str)
        m2 = re.search(r"\[(\w+), #(0x[0-9a-fA-F]+)\]", ins[1].op_str)
        if not (m and m2):
            continue
        addr = int(m.group(1), 0) + int(m2.group(2), 0)
        if addr in selrefs:
            stubs[off] = selrefs[addr]

    # CFString objects: isa, flags(0x7c8), data, length
    cfstrings = {}
    for off in range(CFSTRING[0], CFSTRING[1], 32):
        isa, flags, ptr, length = struct.unpack_from("<QQQQ", data, off)
        if flags != 0x7C8:
            continue
        target = decode_ptr(ptr)
        if 0x64A24 <= target < 0x64A24 + 0x5BB6 and 0 < length < 512:
            text = data[target:target + length].decode("utf-8", "replace")
            cfstrings[off] = text

    # function symbols
    binary = lief.MachO.parse(str(path)).at(0)
    syms = sorted((s.value, s.name) for s in binary.symbols if s.value and s.name)
    sym_addrs = [a for a, _ in syms]

    def symbol_at(addr: int) -> str | None:
        i = bisect.bisect_right(sym_addrs, addr) - 1
        if i >= 0 and syms[i][0] <= addr:
            return syms[i][1]
        return None

    md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
    regs: dict[str, int] = {}
    for ins in md.disasm(data[start:end], start):
        note = ""
        mn, ops = ins.mnemonic, ins.op_str
        parts = [p.strip() for p in ops.split(",")]

        if mn == "adrp" and len(parts) == 2:
            v = IMM.search(parts[1])
            if v:
                regs[parts[0]] = int(v.group(1), 0)
        elif mn in ("add", "sub") and len(parts) == 3 and parts[0] in regs:
            v = IMM.search(parts[2])
            if v:
                val = regs[parts[0]] + (int(v.group(1), 0) if mn == "add" else -int(v.group(1), 0))
                regs[parts[1]] = val
                if val in cfstrings:
                    note = f'  ; CFSTR "{cfstrings[val]}"'
        elif mn in ("ldr", "ldrb") and len(parts) == 2:
            m = re.match(r"\[(\w+)(?:, #(0x[0-9a-fA-F]+))?\]", parts[1])
            if m and m.group(1) in regs:
                val = regs[m.group(1)] + (int(m.group(2), 0) if m.group(2) else 0)
                if val in selrefs:
                    note = f"  ; @selector({selrefs[val]})"
                elif val in cfstrings:
                    note = f'  ; CFSTR "{cfstrings[val]}"'
            regs.pop(parts[0], None)
        elif parts and re.fullmatch(r"[wx]\d+", parts[0]):
            regs.pop(parts[0], None)

        if mn == "bl":
            target = int(ops.lstrip("#"), 0)
            if target in stubs:
                note = f"  ; objc_msgSend({stubs[target]})"
            else:
                name = symbol_at(target)
                if name:
                    note = f"  ; {name}"

        print(f"{ins.address:08x}  {mn:<7} {ops}{note}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
