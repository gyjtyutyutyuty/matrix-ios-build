"""Publish the TryStore aim patches to the live edge.

Three steps, in order:

1. Upload every package to the `FEED` KV namespace as `p:<id>`.
2. Rewrite `feed.json` so the catalogue matches `apple-store/patches/aim/catalog.json`.
3. POST the feed; the worker signs it and bumps the revision.

Run from the repo root:

    python apple-store/ios/tools/publish_patches.py [--skip-kv] [--skip-feed]
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CATALOG = ROOT / "apple-store" / "patches" / "aim" / "catalog.json"
WORKER = ROOT / "apple-store" / "ios" / "server" / "worker"
CONFIG = WORKER / "wrangler.toml"
FEED = WORKER / "feed.json"
TOKEN = ROOT / "apple-store" / "ios" / "secrets" / "feed_admin.token"

BASE = "https://nexium-edge.burgoajustin.workers.dev"
USER_AGENT = "Nexium/2.0.0 CFNetwork/1498.700.2 Darwin/23.6.0"

# The fields the iOS client decodes; anything else stays in catalog.json.
FEED_FIELDS = (
    "id", "name", "project", "subtitle", "detail", "group", "badge",
    "file", "size", "sha256", "packageID", "target", "bundle", "version", "order",
)


def feed_namespace() -> str:
    text = CONFIG.read_text(encoding="utf-8")
    match = re.search(
        r"binding\s*=\s*\"FEED\"[^\[]*?id\s*=\s*\"([0-9a-f]{32})\"",
        text,
        re.S,
    )
    if not match:
        raise SystemExit(f"cannot find the FEED namespace id in {CONFIG}")
    return match.group(1)


def wrangler(args: list[str]) -> subprocess.CompletedProcess[str]:
    command = [
        "wrangler",
        *args,
        "--remote",
        "--config",
        str(CONFIG),
    ]
    return subprocess.run(
        ["cmd", "/d", "/c", *command],
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )


def upload(namespace: str, catalogue: list[dict]) -> bool:
    ok = True
    for item in catalogue:
        source = ROOT / "apple-store" / "patches" / "aim" / item["file"]
        if not source.exists():
            print(f"  MISSING {source}")
            ok = False
            continue
        result = wrangler([
            "kv", "key", "put", f"p:{item['id']}",
            "--namespace-id", namespace,
            "--path", str(source),
        ])
        if result.returncode != 0:
            print(f"  FAIL {item['id']}: {(result.stderr or result.stdout).strip()[:200]}")
            ok = False
        else:
            print(f"  {item['id']:12} {item['size']:>7} B  uploaded")
    return ok


def rewrite_feed(catalogue: list[dict]) -> None:
    feed = json.loads(FEED.read_text(encoding="utf-8"))
    feed["patches"] = [{key: item[key] for key in FEED_FIELDS} for item in catalogue]
    FEED.write_text(json.dumps(feed, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"  feed.json rewritten · {len(feed['patches'])} patches")


def post_feed() -> bool:
    if not TOKEN.exists():
        print(f"  no admin token at {TOKEN.relative_to(ROOT)}")
        return False
    body = FEED.read_bytes()
    request = urllib.request.Request(BASE + "/api/v2/feed", data=body, method="POST")
    request.add_header("User-Agent", USER_AGENT)
    request.add_header("Content-Type", "application/json")
    request.add_header("X-Nexium-Admin", TOKEN.read_text(encoding="utf-8").strip())
    try:
        with urllib.request.urlopen(request, timeout=45) as response:
            payload = json.loads(response.read())
    except urllib.error.HTTPError as error:
        print(f"  feed post failed: {error.code} {error.read()[:160]!r}")
        return False
    revision = (payload.get("data") or {}).get("revision")
    print(f"  feed posted · revision {revision}")
    return payload.get("ok") is True


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-kv", action="store_true")
    parser.add_argument("--skip-feed", action="store_true")
    options = parser.parse_args()

    catalogue = json.loads(CATALOG.read_text(encoding="utf-8"))["patches"]
    if len(catalogue) != 12:
        print(f"warning: catalogue has {len(catalogue)} patches, expected 12")

    ok = True
    if not options.skip_kv:
        print(f"uploading to FEED {feed_namespace()}")
        ok = upload(feed_namespace(), catalogue) and ok

    if not options.skip_feed:
        rewrite_feed(catalogue)
        ok = post_feed() and ok

    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
