#!/usr/bin/env python3
"""Verify the external patch sources against their manifest and payloads.

Every package must open with its own public content key, decrypt to a schema-2
project that targets com.dts.freefireth, and match the manifest entry. The old
External body packages must still match the supplied `antena/` payloads; old
External shader packages and new HOLO shaders must match their expected paths
and payload digests.
"""

from __future__ import annotations

import hashlib
import json
import plistlib
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ROOT = Path(__file__).resolve().parent.parent
PATCHES = ROOT / "feed-source" / "Patches"
ANTENA = ROOT / "antena"
MAGIC = b"3105PATCH\0"
BUNDLE_ID = "com.dts.freefireth"
ASSET = "assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D"
AVATAR_PATH = (
    "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/" + ASSET
)
SHADER_PATH = (
    "Documents/contentcache/Optional/ios/gameassetbundles/"
    "shaders.BMhRmCsrcU9ZiRDgeggTMr1deoc~3D"
)

INDEXER_PACKAGES = {
    "PECHO": "pecho",
    "CUELLO AIM": "cuello",
    "DRAG": "drag",
    "CUELLO BALAS MAGICAS": "magica",
    "CUELLO OB55": "ob55",
    "PECHO ACTUALIZADO": "actualizado",
    "PECHO SIN CABEZA": "sin_cabeza",
}

SHADER_PACKAGES = {
    "By GueboXit EFECT": "8760d918bea9cfcf8c8bc37dfdb5cf5c71d4d9e03dd33a2d79cc2732ee3de1ba",
    "Sangrienta By GueboXit": "55bb6753dbbf9f5d2de71b835d55ffba2cc30448c8c300cd35d6f650cb468f45",
    "calabaza By GueboXit2": "9fdba38945b0e744592957f37adc64ed1a7a4a320d4de00f595972de3f12e982",
    "Smoke Nebula": "ae9c8374c320578db5fe885a6ce7d27c6e2b51e2906053c60543e9bda47dbb1b",
    "CARABELA By GueboXit": "8a2eddb91731b7b73694fad0cd1c50e2f2c58f899fd74d35722b9bc380c1f3e4",
}


def open_package(path: Path) -> tuple[int, str, dict]:
    raw = path.read_bytes()
    if not raw.startswith(MAGIC):
        raise ValueError("not a 3105PATCH container")
    envelope = plistlib.loads(raw[len(MAGIC):])
    key = envelope.get("publicContentKey")
    if not key or len(key) != 32:
        raise ValueError("missing public content key")
    version = int(envelope.get("schemaVersion", 1))
    package_id = str(envelope["packageID"])
    sealed = envelope["encryptedPayload"]
    aad = f"3105PATCH/v{version}/payload/{package_id}".encode()
    payload = plistlib.loads(AESGCM(key).decrypt(sealed[:12], sealed[12:], aad))
    return version, package_id, payload["project"]


def main() -> int:
    manifest = json.loads((PATCHES / "manifest.json").read_text(encoding="utf-8"))
    failures = 0
    checked = 0

    for entry in manifest:
        path = PATCHES / entry["package"]
        if not path.is_file():
            print(f"FAIL missing {entry['package']}")
            failures += 1
            continue
        try:
            version, package_id, project = open_package(path)
        except Exception as exc:  # noqa: BLE001 - report the package name
            print(f"FAIL {entry['package']}: {exc}")
            failures += 1
            continue

        checked += 1
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        problems = []
        if version != 2:
            problems.append(f"schema {version}")
        if digest != entry["sha256"]:
            problems.append("sha256 differs from manifest")
        if project.get("name") != entry["name"]:
            problems.append(f"name {project.get('name')!r}")
        if project.get("bundleIdentifiers"):
            if BUNDLE_ID not in project["bundleIdentifiers"]:
                problems.append("wrong project bundle identifier")
        elif any(rule.get("bundleID") != BUNDLE_ID for rule in project.get("rules") or []):
            problems.append("wrong rule bundle identifier")
        if not project.get("rules"):
            problems.append("no rules")

        name = entry["name"]
        if name in INDEXER_PACKAGES:
            folder = INDEXER_PACKAGES[name]
            asset_path = ANTENA / folder / ASSET
            carried = project["rules"][0].get("replacementData") or b""
            if not asset_path.is_file():
                problems.append(f"missing antena/{folder}/{ASSET}")
            elif hashlib.sha256(carried).digest() != hashlib.sha256(asset_path.read_bytes()).digest():
                problems.append(f"payload does not match antena/{folder}")
            if not carried.startswith(b"UnityFS"):
                problems.append("payload is not a UnityFS bundle")
            if project["rules"][0]["relativePath"] != AVATAR_PATH:
                problems.append("wrong replacement path")

        if name in SHADER_PACKAGES:
            carried = project["rules"][0].get("replacementData") or b""
            if hashlib.sha256(carried).hexdigest() != SHADER_PACKAGES[name]:
                problems.append("payload does not match supplied shader dump")
            if project["rules"][0]["relativePath"] != SHADER_PATH:
                problems.append("wrong shader replacement path")

        if problems:
            failures += 1
            print(f"FAIL {name}: {', '.join(problems)}")
        else:
            print(f"ok   {name:<24} {len(path.read_bytes()):>9} bytes  {digest[:12]}")

    print(f"\n{checked} of {len(manifest)} packages opened; {failures} problem(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
