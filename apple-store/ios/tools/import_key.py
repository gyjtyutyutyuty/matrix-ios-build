"""Enrol a key minted outside the edge into the licence registry.

The app only trusts keys that live in the `LICENSES` KV (or that Global Key
Control can resolve). Panels and local keygens hand out keys nobody can look
up, which the app reports as "Key inexistente". This imports them.

    python apple-store/ios/tools/import_key.py NEXM-29AE31-7B1393-7C4242
    python apple-store/ios/tools/import_key.py NEXM-... --days 90
    python apple-store/ios/tools/import_key.py NEXM-... --expires 2027-01-08

The admin token is read from secrets/feed_admin.token, or passed with
--token / NEXIUM_ADMIN.
"""

from __future__ import annotations

import argparse
import datetime
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOKEN_FILE = ROOT / "secrets" / "feed_admin.token"
DEFAULT_API = "https://nexium-edge.burgoajustin.workers.dev"
USER_AGENT = "Nexium/2.0.0 CFNetwork/1498.700.2 Darwin/23.6.0"


def admin_token(explicit: str) -> str:
    if explicit:
        return explicit.strip()
    from_env = os.environ.get("NEXIUM_ADMIN", "").strip()
    if from_env:
        return from_env
    try:
        return TOKEN_FILE.read_text(encoding="utf-8").strip()
    except OSError as error:
        raise SystemExit(f"no admin token: {error}") from error


def expiry_from(value: str) -> int | None:
    if not value:
        return None
    try:
        moment = datetime.datetime.fromisoformat(value)
    except ValueError as error:
        raise SystemExit(f"fecha inválida: {value}") from error
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=datetime.timezone.utc)
    # End of the named day, so a date never lands in the past by hours.
    moment = moment.replace(hour=23, minute=59, second=59)
    return int(moment.timestamp())


def main(argv: list[str]) -> None:
    parser = argparse.ArgumentParser(description="import licence keys into the edge")
    parser.add_argument("keys", nargs="+")
    parser.add_argument("--days", type=int, default=30)
    parser.add_argument("--expires", default="", help="YYYY-MM-DD; overrides --days")
    parser.add_argument("--plan", default="EXTERNAL")
    parser.add_argument("--api", default=os.environ.get("NEXIUM_API", DEFAULT_API))
    parser.add_argument("--token", default="")
    args = parser.parse_args(argv)

    token = admin_token(args.token)
    expires = expiry_from(args.expires)
    entries = []
    for key in args.keys:
        entry = {"key": key.upper().strip()}
        if expires:
            entry["expires"] = expires
        entries.append(entry)

    body = json.dumps({"keys": entries, "days": args.days, "plan": args.plan}).encode()
    request = urllib.request.Request(
        args.api.rstrip("/") + "/api/v2/admin/import",
        data=body,
        method="POST",
        headers={
            "Content-Type": "application/json",
            "X-Nexium-Admin": token,
            "User-Agent": USER_AGENT,
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            answer = json.loads(response.read().decode("utf-8", "replace") or "{}")
    except urllib.error.HTTPError as error:
        print(f"HTTP {error.code}: {error.read().decode('utf-8', 'replace')[:300]}")
        raise SystemExit(1) from error
    except urllib.error.URLError as error:
        print(f"sin conexión: {error.reason}")
        raise SystemExit(1) from error

    data = answer.get("data") or {}
    for item in data.get("imported") or []:
        stamp = datetime.datetime.fromtimestamp(item["expires"], datetime.timezone.utc)
        print(f"ok      {item['key']}  vence {stamp:%Y-%m-%d}")
    for item in data.get("skipped") or []:
        print(f"omitida {item['key']}  ({item['reason']})")
    if not answer.get("ok"):
        print(json.dumps(answer)[:300])
        raise SystemExit(1)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main(sys.argv[1:])
