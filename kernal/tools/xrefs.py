#!/usr/bin/env python3
"""Find ADRP+ADD / ADRP+LDR xrefs to virtual addresses in an arm64 Mach-O.

Usage:
    python kernal/tools/xrefs.py <macho> <addr>[:<addr>...]
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import capstone

IMM = re.compile(r"#(-?0x[0-9a-fA-F]+|-?\d+)")


def imm_of(op: str) -> int | None:
    m = IMM.search(op)
    return int(m.group(1), 0) if m else None


def main(argv: list[str]) -> int:
    path = Path(argv[1])
    targets = {int(p, 0) for spec in argv[2:] for p in spec.split(",")}
    data = path.read_bytes()

    md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
    md.detail = False

    # text range from the section table would be nicer; these files use the
    # standard 0x4000 start.
    start, end = 0x4000, 0x4000 + 0x53ABC
    regs: dict[str, int] = {}
    hits: list[tuple[int, int, str]] = []

    for ins in md.disasm(data[start:end], start):
        mn, ops = ins.mnemonic, ins.op_str
        parts = [p.strip() for p in ops.split(",")]

        if mn == "adrp" and len(parts) == 2:
            v = imm_of(parts[1])
            if v is None:
                regs.pop(parts[0], None)
            else:
                regs[parts[0]] = v
            continue

        if mn in ("add", "sub") and len(parts) == 3:
            base, dst = parts[0], parts[1]
            v = imm_of(parts[2])
            if base in regs and v is not None:
                val = regs[base] + (v if mn == "add" else -v)
                if val in targets:
                    hits.append((ins.address, val, f"{mn} {ops}"))
                regs[dst] = val
            else:
                regs.pop(dst, None)
            continue

        if mn in ("ldr", "ldrb", "ldrh", "ldrsw") and len(parts) == 2:
            m = re.match(r"\[(\w+)(?:,\s*#(-?0x[0-9a-fA-F]+|-?\d+))?\]", parts[1])
            if m and m.group(1) in regs:
                off = int(m.group(2), 0) if m.group(2) else 0
                val = regs[m.group(1)] + off
                if val in targets:
                    hits.append((ins.address, val, f"{mn} {ops}"))
            regs.pop(parts[0], None)
            continue

        # any other instruction writing a tracked register invalidates it
        if parts and re.fullmatch(r"[wx]\d+", parts[0]):
            regs.pop(parts[0], None)

    for pc, val, text in hits:
        print(f"{pc:#08x} -> {val:#08x}  {text}")

    print(f"\n{len(hits)} xrefs to {len(targets)} targets")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
