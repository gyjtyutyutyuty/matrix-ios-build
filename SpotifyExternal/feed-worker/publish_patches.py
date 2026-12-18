#!/usr/bin/env python3
"""Publish the 20 Spotify External patch packages to the public signed feed.

The source packages stay in `SpotifyExternal/feed-source/Patches/`; this
script builds the manifest the iOS client expects, signs its exact bytes with
the pinned Ed25519 manifest key, and uploads the packages, manifest and
signature to the `SPOTIFY_EXTERNAL_PATCHES` KV namespace.

Usage:
    python publish_patches.py --key-file <path-to-manifest-signing-key>

The key file is the base64 PKCS#8 DER key whose public half matches the app's
pinned `manifestPublicKeyBase64`.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import urllib.parse
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parents[1]
PATCH_DIR = ROOT / "feed-source" / "Patches"
SOURCE_MANIFEST = PATCH_DIR / "manifest.json"
WORKER_DIR = Path(__file__).resolve().parent
WRANGLER_CONFIG = WORKER_DIR / "wrangler.toml"
NAMESPACE_ID = "6223175333f14f9c8bea7eb41e7c1e4e"
PUBLIC_BASE = "https://spotify-external-feed.burgoajustin.workers.dev"
EXPECTED_PUBLIC_KEY = "RrxJgZTY9C41WTQyO6+XNHmXp4jI7p6H2ppKwj2qC2o="
PREFIX = "spotify-external/"
MAX_PACKAGE_BYTES = 8 * 1024 * 1024


def fail(message: str) -> None:
    raise SystemExit(f"FAIL: {message}")


def load_signing_key(path: Path) -> Ed25519PrivateKey:
    raw = path.read_bytes()
    try:
        der = base64.b64decode(raw.strip(), validate=True)
        key = serialization.load_der_private_key(der, password=None)
    except Exception as error:  # noqa: BLE001 - report key format problems
        fail(f"cannot load manifest signing key {path}: {error}")
    if not isinstance(key, Ed25519PrivateKey):
        fail("manifest signing key is not Ed25519")
    public = key.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )
    if base64.b64encode(public).decode("ascii") != EXPECTED_PUBLIC_KEY:
        fail("manifest signing key does not match the public key pinned in the app")
    return key


def build_manifest() -> tuple[dict, dict[str, Path]]:
    entries = json.loads(SOURCE_MANIFEST.read_text(encoding="utf-8"))
    if not isinstance(entries, list) or len(entries) != 20:
        fail(f"expected 20 source manifest entries, found {len(entries) if isinstance(entries, list) else '?'}")

    patches = []
    blobs: dict[str, Path] = {}
    seen_files: set[str] = set()
    seen_ids: set[str] = set()
    seen_names: set[str] = set()
    for entry in entries:
        name = str(entry["name"]).strip()
        file = str(entry["package"]).strip()
        if file in seen_files or name in seen_names or str(entry["packageID"]).upper() in seen_ids:
            fail(f"duplicate manifest identity: {file}")
        seen_files.add(file)
        seen_names.add(name)
        seen_ids.add(str(entry["packageID"]).upper())
        path = PATCH_DIR / file
        if not path.is_file():
            fail(f"missing package: {file}")
        data = path.read_bytes()
        if len(data) != int(entry["bytes"]) or len(data) > MAX_PACKAGE_BYTES:
            fail(f"size mismatch or oversized package: {file}")
        digest = hashlib.sha256(data).hexdigest()
        if digest != str(entry["sha256"]).lower():
            fail(f"sha256 mismatch for source manifest entry: {file}")
        url = (
            f"{PUBLIC_BASE}/patches/trystore/"
            f"{urllib.parse.quote(file, safe='')}?v={digest}"
        )
        patches.append({
            "file": file,
            "name": name,
            "url": url,
            "sha256": digest,
            "size": len(data),
            "schemaVersion": 2,
            "isPasswordProtected": False,
        })
        blobs[file] = path

    patches.sort(key=lambda item: item["file"].lower())
    manifest = {
        "schemaVersion": 1,
        "project": "trystore",
        "updatedAt": "2026-12-18T00:00:00.000Z",
        "patches": patches,
    }
    return manifest, blobs


def wrangler(*args: str) -> None:
    executable = os.environ.get("WRANGLER_BIN") or (
        "wrangler.cmd" if os.name == "nt" else "wrangler"
    )
    command = [
        executable,
        "kv",
        "key",
        "put",
        *args,
        "--namespace-id",
        NAMESPACE_ID,
        "--remote",
    ]
    result = subprocess.run(
        command,
        cwd=WORKER_DIR,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if result.returncode != 0:
        sys.stderr.write(result.stdout)
        sys.stderr.write(result.stderr)
        fail("wrangler upload failed")


def upload_bytes(key: str, data: bytes) -> None:
    with tempfile.NamedTemporaryFile(delete=False) as handle:
        handle.write(data)
        temporary = Path(handle.name)
    try:
        wrangler(key, "--path", str(temporary))
    finally:
        temporary.unlink(missing_ok=True)


def sign(key: Ed25519PrivateKey, body: bytes) -> str:
    signature = key.sign(body)
    return base64.urlsafe_b64encode(signature).rstrip(b"=").decode("ascii")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--key-file", required=True, type=Path)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    key = load_signing_key(args.key_file)
    manifest, blobs = build_manifest()
    body = json.dumps(manifest, ensure_ascii=False, indent=2).encode("utf-8")
    signature = sign(key, body)
    print(f"manifest {len(body)} bytes, {len(manifest['patches'])} packages, signature {signature[:12]}...")
    for entry in manifest["patches"]:
        print(f"  {entry['file']:40s} {entry['size']:>9d} {entry['sha256'][:12]}")
    if args.dry_run:
        return 0

    for file, path in blobs.items():
        upload_bytes(PREFIX + "patches/" + file, path.read_bytes())
        print(f"uploaded {file}")
    upload_bytes(PREFIX + "manifest.json", body)
    upload_bytes(PREFIX + "manifest.sig", signature.encode("utf-8"))
    print("published manifest and signature")
    return 0


if __name__ == "__main__":
    sys.exit(main())
