#!/usr/bin/env python3
"""Extract every URL literal from an IPA, grouped by host and source file.

Usage:
    python kernal/tools/scan_urls.py <ipa> [--json out.json] [--min-size 0]
"""
from __future__ import annotations

import argparse
import collections
import json
import re
import zipfile
from pathlib import Path

URL = re.compile(rb"(?:https?|wss?)://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+")
TRAIL = b".,;:)]}'\"\\"


def clean(raw: bytes) -> str:
    text = raw.rstrip(TRAIL).decode("utf-8", "replace")
    return text


def host_of(url: str) -> str:
    rest = url.split("://", 1)[1]
    return rest.split("/", 1)[0].split("?", 1)[0]


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("ipa")
    ap.add_argument("--json")
    ap.add_argument("--min-size", type=int, default=0)
    args = ap.parse_args(argv[1:])

    ipa = Path(args.ipa)
    found: dict[str, dict] = {}
    with zipfile.ZipFile(ipa) as z:
        for info in z.infolist():
            if info.is_dir() or info.file_size < args.min_size:
                continue
            data = z.read(info)
            for match in URL.finditer(data):
                url = clean(match.group(0))
                if len(url) < 12 or len(url) > 500:
                    continue
                entry = found.setdefault(url, {"url": url, "count": 0, "files": set()})
                entry["count"] += 1
                entry["files"].add(info.filename.split("/")[-1])

    hosts: dict[str, list[str]] = collections.defaultdict(list)
    for url, entry in found.items():
        hosts[host_of(url)].append(url)

    print(f"ipa     {ipa.name}")
    print(f"unique  {len(found)} urls on {len(hosts)} hosts\n")
    for host in sorted(hosts):
        urls = sorted(hosts[host])
        print(f"{host}  ({len(urls)})")
        for url in urls:
            files = ",".join(sorted(found[url]["files"]))
            print(f"  {url}")
            print(f"      x{found[url]['count']}  [{files}]")
        print()

    if args.json:
        payload = {
            "ipa": str(ipa),
            "unique_urls": len(found),
            "hosts": {h: sorted(u) for h, u in sorted(hosts.items())},
            "urls": [
                {"url": u, "count": e["count"], "files": sorted(e["files"])}
                for u, e in sorted(found.items())
            ],
        }
        Path(args.json).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        print(f"json    {args.json}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(argv=__import__("sys").argv))
