#!/usr/bin/env python3
"""Inventory every .ipa under the workspace: size, sha256, bundle id, version, app name."""
from __future__ import annotations

import hashlib
import json
import plistlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "kernal" / "inventory"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def info(path: Path) -> dict:
    try:
        with zipfile.ZipFile(path) as z:
            apps = sorted({n.split("/")[1] for n in z.namelist() if n.startswith("Payload/") and n.count("/") > 2})
            if not apps:
                return {"error": "no .app"}
            app = f"Payload/{apps[0]}"
            pl = plistlib.loads(z.read(f"{app}/Info.plist"))
            return {
                "bundle": pl.get("CFBundleIdentifier", ""),
                "name": pl.get("CFBundleDisplayName") or pl.get("CFBundleName") or apps[0].removesuffix(".app"),
                "short": pl.get("CFBundleShortVersionString", ""),
                "build": pl.get("CFBundleVersion", ""),
                "exec": pl.get("CFBundleExecutable", ""),
                "signed": any(n.startswith(f"{app}/_CodeSignature/") for n in z.namelist()),
            }
    except Exception as exc:  # noqa: BLE001
        return {"error": str(exc)[:120]}


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    rows = []
    for path in sorted(ROOT.rglob("*.ipa")):
        if any(part in {".git", "node_modules", "cr-assist", "pgsql", "artex-0.7.0-windows-amd64"} for part in path.parts):
            continue
        meta = info(path)
        rows.append({
            "path": str(path.relative_to(ROOT)),
            "bytes": path.stat().st_size,
            "sha256": sha256(path),
            **meta,
        })
    rows.sort(key=lambda r: r["path"].lower())
    (OUT / "ipas.json").write_text(json.dumps(rows, indent=2) + "\n", encoding="utf-8")

    lines = ["| # | file | MB | bundle | version | build | sha256 |", "|---|---|---|---|---|---|---|"]
    for i, r in enumerate(rows, 1):
        lines.append(
            f"| {i} | {r['path']} | {r['bytes'] / 1048576:.1f} | {r.get('bundle', r.get('error', ''))} | "
            f"{r.get('short', '')} | {r.get('build', '')} | {r['sha256'][:16]} |"
        )
    (OUT / "ipas.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    for line in lines:
        print(line)
    print(f"\n{len(rows)} ipas")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
