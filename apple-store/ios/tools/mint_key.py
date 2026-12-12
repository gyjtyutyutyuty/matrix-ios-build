"""Mint or inspect license keys in the server registry.

    python apple-store/ios/tools/mint_key.py --days 30
    python apple-store/ios/tools/mint_key.py --days 90 --key NEXM-AB12-CD34-EF56
    python apple-store/ios/tools/mint_key.py --list
    python apple-store/ios/tools/mint_key.py --release NEXM-DEMO-2026-0001
    python apple-store/ios/tools/mint_key.py --revoke NEXM-AB12-CD34-EF56
"""

from __future__ import annotations

import argparse
import json
import os
import secrets
import string
import sys
import time
from pathlib import Path

REGISTRY = Path(__file__).resolve().parents[1] / "server" / ".cache" / "licenses.json"
ALPHABET = string.ascii_uppercase + string.digits


def load() -> dict:
    if REGISTRY.exists():
        try:
            return json.loads(REGISTRY.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            return {}
    return {}


def save(data: dict) -> None:
    REGISTRY.parent.mkdir(parents=True, exist_ok=True)
    tmp = REGISTRY.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2, sort_keys=True), encoding="utf-8")
    os.replace(tmp, REGISTRY)


def block() -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(4))


def main(argv: list[str]) -> None:
    parser = argparse.ArgumentParser(description="license key registry")
    parser.add_argument("--key")
    parser.add_argument("--days", type=int, default=30)
    parser.add_argument("--plan", default="EXTERNAL")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--release")
    parser.add_argument("--revoke")
    args = parser.parse_args(argv)

    registry = load()

    if args.list:
        if not registry:
            print("registry empty")
            return
        now = int(time.time())
        for key, entry in sorted(registry.items()):
            days = max(0, (int(entry["expires"]) - now) // 86_400)
            device = entry.get("device") or "—"
            flag = " REVOKED" if entry.get("revoked") else ""
            print(f"{key}  {entry['plan']:<9} {days:>4}d  device={device[:16]:<16}{flag}")
        return

    if args.release:
        key = args.release.upper()
        if key not in registry:
            raise SystemExit("key not found")
        registry[key]["device"] = None
        save(registry)
        print(f"released {key}")
        return

    if args.revoke:
        key = args.revoke.upper()
        if key not in registry:
            raise SystemExit("key not found")
        registry[key]["revoked"] = True
        save(registry)
        print(f"revoked {key}")
        return

    key = (args.key or f"NEXM-{block()}-{block()}-{block()}").upper()
    now = int(time.time())
    registry[key] = {
        "plan": args.plan,
        "device": None,
        "issued": now,
        "expires": now + args.days * 86_400,
        "revoked": False,
    }
    save(registry)
    print(f"minted {key}  plan={args.plan}  days={args.days}")


if __name__ == "__main__":
    main(sys.argv[1:])
