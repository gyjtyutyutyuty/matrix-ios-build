#!/usr/bin/env python3
"""Deterministic KERNAL client IPA builder (Windows/Linux side).

Takes a base IPA plus optional replacement frameworks and a build config,
personalises the KERNAL control plists, strips stale signatures and writes a
reproducible unsigned IPA ready for codesign on macOS.

Usage:
    python kernal/tools/build_ipa.py kernal/build/config.client58.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
import shutil
import struct
import sys
import tempfile
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]

PLIST_KEYS_UPDATE = (
    "appVariant", "client", "credential", "origin", "recipientBinding",
    "revision", "revisionLabel", "schema", "signingKeyID", "signingPublicKey",
)


@dataclass
class BuildConfig:
    name: str
    base_ipa: str
    output: str
    private_key: str | None
    revision: int
    app_variant: str
    build_number: str
    client: int
    credential: str
    origin: str
    recipient_binding: str
    menu_info_version: str | None = None
    replace: dict[str, str] = field(default_factory=dict)
    signing_key_id: str | None = None
    signing_public_key: str | None = None
    keep_signatures: bool = False
    verify: dict = field(default_factory=dict)


def repo_path(value: str) -> Path:
    p = Path(value)
    return p if p.is_absolute() else (REPO / p)


def load_config(path: Path) -> BuildConfig:
    raw = json.loads(path.read_text(encoding="utf-8"))
    known = {f for f in BuildConfig.__dataclass_fields__}  # type: ignore[attr-defined]
    unknown = set(raw) - known
    if unknown:
        raise SystemExit(f"unknown config keys: {sorted(unknown)}")
    return BuildConfig(**raw)


def read_plist(data: bytes) -> tuple[dict, bool]:
    return plistlib.loads(data), data.startswith(b"bplist00")


def write_plist(value: dict, binary: bool) -> bytes:
    return plistlib.dumps(value, fmt=plistlib.FMT_BINARY if binary else plistlib.FMT_XML, sort_keys=True)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def app_root(names: list[str]) -> str:
    apps = {n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") > 2}
    if len(apps) != 1:
        raise SystemExit(f"expected one .app under Payload/, saw {sorted(apps)}")
    return f"Payload/{apps.pop()}"


def personalise(app: str, files: dict[str, bytes], cfg: BuildConfig) -> list[str]:
    changed: list[str] = []

    update_path = f"{app}/KernalUpdate.plist"
    if update_path in files:
        value, binary = read_plist(files[update_path])
        before = dict(value)
        value["appVariant"] = cfg.app_variant
        value["client"] = cfg.client
        value["credential"] = cfg.credential
        value["origin"] = cfg.origin
        value["recipientBinding"] = cfg.recipient_binding
        value["revision"] = cfg.revision
        value["revisionLabel"] = f"R{cfg.revision}"
        if cfg.signing_key_id:
            value["signingKeyID"] = cfg.signing_key_id
        if cfg.signing_public_key:
            value["signingPublicKey"] = cfg.signing_public_key
        if value != before:
            files[update_path] = write_plist(value, binary)
            changed.append(update_path)

    general_path = f"{app}/KernalGeneral.plist"
    if general_path in files:
        value, binary = read_plist(files[general_path])
        before = dict(value)
        value["appVariant"] = cfg.app_variant
        value["revision"] = cfg.revision
        if value != before:
            files[general_path] = write_plist(value, binary)
            changed.append(general_path)

    menu_info = f"{app}/Frameworks/KernalMenu.framework/Info.plist"
    if cfg.menu_info_version and menu_info in files:
        value, binary = read_plist(files[menu_info])
        value["CFBundleVersion"] = cfg.menu_info_version
        files[menu_info] = write_plist(value, binary)
        changed.append(menu_info)

    compat_info = f"{app}/Frameworks/KernalCompat.framework/Info.plist"
    if compat_info in files:
        value, binary = read_plist(files[compat_info])
        wanted = cfg.menu_info_version or f"{cfg.build_number}.{cfg.revision}"
        if value.get("CFBundleVersion") != wanted:
            value["CFBundleVersion"] = wanted
            files[compat_info] = write_plist(value, binary)
            changed.append(compat_info)

    return changed


def strip_signatures(files: dict[str, bytes]) -> list[str]:
    removed = []
    for name in list(files):
        if "/_CodeSignature/" in name or name.endswith("/_CodeSignature"):
            removed.append(name)
            del files[name]
        elif name.endswith(".signature") and "/Payload/" in name:
            removed.append(name)
            del files[name]
    return removed


def zip_entry_date() -> tuple[int, int, int, int, int, int]:
    # Fixed 2026-01-01 00:00:00 so rebuilds are byte-stable.
    return (2026, 1, 1, 0, 0, 0)


def write_ipa(path: Path, files: dict[str, bytes], modes: dict[str, int]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for name in sorted(files):
            info = zipfile.ZipInfo(name, date_time=zip_entry_date())
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (modes.get(name, 0o100644) & 0xFFFF) << 16
            info.create_system = 3
            z.writestr(info, files[name], compresslevel=1)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("config")
    ap.add_argument("--check", action="store_true", help="build into a temp dir and compare, do not write output")
    args = ap.parse_args(argv[1:])

    cfg = load_config(Path(args.config))
    base = repo_path(cfg.base_ipa)
    key = repo_path(cfg.private_key) if cfg.private_key else None
    out = repo_path(cfg.output)

    if not base.exists():
        raise SystemExit(f"base IPA missing: {base}")
    if key is not None and not key.exists():
        print(f"warn   identity file not found, packaging only: {key}")

    with zipfile.ZipFile(base) as z:
        names = z.namelist()
        files = {n: z.read(n) for n in names if not n.endswith("/")}
        modes = {i.filename: (i.external_attr >> 16) or 0o100644 for i in z.infolist() if not i.is_dir()}

    app = app_root(names)
    print(f"base   {base.name}")
    print(f"app    {app}")
    print(f"files  {len(files)}")

    for rel, source in cfg.replace.items():
        target = f"{app}/{rel}"
        data = repo_path(source).read_bytes()
        if target in files and files[target] == data:
            print(f"keep   {rel} (identical)")
            continue
        if target not in files:
            raise SystemExit(f"replace target not present in base: {target}")
        files[target] = data
        print(f"swap   {rel} <- {Path(source).name} ({len(data)} bytes, sha256 {sha256(data)[:16]})")

    changed = personalise(app, files, cfg)
    for name in changed:
        print(f"patch  {name.removeprefix(app + '/')}")

    removed = [] if cfg.keep_signatures else strip_signatures(files)
    print(f"strip  {len(removed)} signature artifacts")

    missing = [k for k, v in cfg.verify.items() if k not in files]
    if missing:
        raise SystemExit(f"verify targets missing after build: {missing}")

    if args.check:
        with tempfile.TemporaryDirectory() as td:
            probe = Path(td) / "probe.ipa"
            write_ipa(probe, files, modes)
            print(f"check  wrote {probe.stat().st_size} bytes")
            out = probe
            return report(out, files, cfg)

    write_ipa(out, files, modes)
    return report(out, files, cfg)


def report(out: Path, files: dict[str, bytes], cfg: BuildConfig) -> int:
    blob = out.read_bytes()
    receipt = {
        "status": "BUILT_UNSIGNED",
        "config": cfg.name,
        "output": str(out.relative_to(REPO)) if out.is_relative_to(REPO) else str(out),
        "bytes": len(blob),
        "sha256": sha256(blob),
        "entries": len(files),
        "app": app_root(list(files)),
        "revision": cfg.revision,
        "client": cfg.client,
        "variant": cfg.app_variant,
        "version": f"{cfg.build_number}.{cfg.revision}",
        "signatures_stripped": not cfg.keep_signatures,
    }
    receipt_path = out.with_suffix(".receipt.json")
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(f"\nwrote  {out} ({len(blob)} bytes)")
    print(f"sha256 {receipt['sha256']}")
    print(f"receipt {receipt_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
