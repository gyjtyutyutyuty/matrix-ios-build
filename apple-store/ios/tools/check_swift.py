#!/usr/bin/env python3
"""Cheap static checks for the Nexium sources.

There is no Swift compiler on the Windows workstation, so this catches the two
mistakes that a missing compiler hides until the Mac build: unbalanced
delimiters and a top-level type declared twice. It is not a type checker.

Usage:
    python tools/check_swift.py
"""

from __future__ import annotations

import pathlib
import re
import sys
from collections import defaultdict

ROOT = pathlib.Path(__file__).resolve().parent.parent / "Nexium"
DECL = re.compile(r"^(?:public |internal |private |fileprivate )?(?:final )?(struct|enum|class|protocol|actor) (\w+)")


def strip_and_check(path: pathlib.Path) -> tuple[list[str], str]:
    failures: list[str] = []
    raw = path.read_bytes()
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as error:
        return [f"{path}: not utf-8 ({error})"], ""

    depth = 0
    in_string = False
    in_line_comment = False
    in_block = 0
    index = 0
    while index < len(text):
        ch = text[index]
        nxt = text[index + 1] if index + 1 < len(text) else ""
        if in_line_comment:
            if ch == "\n":
                in_line_comment = False
            index += 1
            continue
        if in_block:
            if ch == "/" and nxt == "*":
                in_block += 1
                index += 2
                continue
            if ch == "*" and nxt == "/":
                in_block -= 1
                index += 2
                continue
            index += 1
            continue
        if in_string:
            if ch == "\\":
                index += 2
                continue
            if ch == '"':
                in_string = False
            index += 1
            continue
        if ch == "/" and nxt == "/":
            in_line_comment = True
            index += 2
            continue
        if ch == "/" and nxt == "*":
            in_block = 1
            index += 2
            continue
        if ch == '"':
            in_string = True
            index += 1
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth < 0:
                failures.append(f"{path}: negative brace depth at byte {index}")
                break
        index += 1
    if depth != 0:
        failures.append(f"{path}: unbalanced braces ({depth})")
    return failures, text


def main() -> int:
    if not ROOT.is_dir():
        print(f"missing {ROOT}", file=sys.stderr)
        return 2

    failures: list[str] = []
    types: dict[str, list[str]] = defaultdict(list)
    files = sorted(ROOT.rglob("*.swift"))
    for path in files:
        found, text = strip_and_check(path)
        failures.extend(found)
        for line in text.splitlines():
            if line and not line[0].isspace():
                match = DECL.match(line)
                if match:
                    types[match.group(2)].append(str(path.relative_to(ROOT)))

    for name, paths in sorted(types.items()):
        if len(paths) > 1:
            failures.append(f"duplicate top-level type {name}: {', '.join(paths)}")

    for failure in failures:
        print(f"FAIL {failure}")
    print(f"{len(files)} Swift files, {len(types)} top-level types, {len(failures)} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
