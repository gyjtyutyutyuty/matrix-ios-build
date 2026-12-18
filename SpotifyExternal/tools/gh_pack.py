#!/usr/bin/env python3
"""Build the External iOS patch library for Free Fire TH (com.dts.freefireth).

Container format (matches ThreeOneOSFive/helpers/PatchPackageCodec.swift):

    3105PATCH\\0  +  binary plist Envelope
    Envelope.encryptedPayload = nonce(12) || AES-256-GCM ciphertext+tag
    AAD = "3105PATCH/v<schema>/payload/<PACKAGE-UUID>"

The public-key envelope is deliberate: these packages ship inside the IPA and
must open without a licence or feed round-trip. The app only accepts this shape
for the local Patches folder.

Usage:
    python tools/gh_pack.py --all
    python tools/gh_pack.py --source raw.3105 --name "HOLO AZUL"
    python tools/gh_pack.py --asset assetindexer.bin --name "PECHO" \
        --path Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import plistlib
import secrets
import sys
import uuid
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

MAGIC = b"3105PATCH\0"
SCHEMA = 2
BUNDLE_ID = "com.dts.freefireth"
AVATAR_FILE = "assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D"
AVATAR_PATH = (
    "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/"
    + AVATAR_FILE
)
SHADER_PATH = (
    "Documents/contentcache/Optional/ios/gameassetbundles/"
    "shaders.BMhRmCsrcU9ZiRDgeggTMr1deoc~3D"
)
SHADER_FILE = "shaders.BMhRmCsrcU9ZiRDgeggTMr1deoc~3D"

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ThreeOneOSFive" / "Patches"
RAW = ROOT.parent / "out" / "patches" / "raw"
ANTENA = Path(
    os.environ.get(
        "GH_ANTENA",
        str(Path(os.environ.get("TEMP", "/tmp")) / "opencode" / "antena"),
    )
)
SHADERS = Path(
    os.environ.get(
        "GH_SHADERS",
        str(Path(os.environ.get("USERPROFILE", str(Path.home()))) / "Downloads"),
    )
)

# name -> source package in out/patches/raw
LIBRARY = {
    "HOLO AZUL": "HOLO AZUL ARMA.3105",
    "HOLO BLANCO CELESTE": "HOLO BLANCO Y CELESTE.3105",
    "HOLO PERSONAJE AMARILLO": "HOLO PERSONAJE AMARILLO.3105",
    "HOLO PERSONAJES": "HOLO PERSONAJES.3105",
    "HOLO RAIMBOW": "HOLO RAIMBOW 2.3105",
    "HOLO RAIMBOW V2": "HOLOGRAMA V2.3105",
    "HOLO VERDE": "HOLOGRAMA VERDE.3105",
    "AVATAR TXT": "TXT 1.3105",
}

# name -> folder in antena/ holding the dPZC-stock assetindexer payload
INDEXER_PATCHES = {
    "PECHO": "pecho",
    "CUELLO AIM": "cuello",
    "DRAG": "drag",
    "CUELLO BALAS MAGICAS": "magica",
    "CUELLO OB55": "ob55",
    "PECHO ACTUALIZADO": "actualizado",
    "PECHO SIN CABEZA": "sin_cabeza",
}

# name -> folder containing shaders.BMhRm... in Downloads (or GH_SHADERS)
SHADER_PATCHES = {
    "By GueboXit EFECT": "EFECT",
    "Sangrienta By GueboXit": "Sangrienta",
    "calabaza By GueboXit2": "calabaza",
    "Smoke Nebula": "Smoke Nebula",
    "CARABELA By GueboXit": "CARABELA",
}


def read_public(path: Path) -> dict:
    raw = path.read_bytes()
    if not raw.startswith(MAGIC):
        raise ValueError(f"{path.name}: not a 3105PATCH container")
    env = plistlib.loads(raw[len(MAGIC):])
    key = env.get("publicContentKey")
    if not key or len(key) != 32:
        raise ValueError(f"{path.name}: no public content key")
    version = int(env.get("schemaVersion", 1))
    package_id = str(env["packageID"])
    sealed = env["encryptedPayload"]
    aad = f"3105PATCH/v{version}/payload/{package_id}".encode()
    payload = plistlib.loads(AESGCM(key).decrypt(sealed[:12], sealed[12:], aad))
    project = payload.get("project", payload)
    project["id"] = package_id
    return project


def make_project(name: str, rules: list[dict], project_id: str | None = None) -> dict:
    now = dt.datetime.utcnow().replace(microsecond=0)
    return {
        "id": project_id or str(uuid.uuid4()).upper(),
        "name": name,
        "createdAt": now,
        "updatedAt": now,
        "bundleIdentifiers": [BUNDLE_ID],
        "directories": [],
        "rules": rules,
    }


def make_rule(path: str, data: bytes) -> dict:
    return {
        "id": str(uuid.uuid4()).upper(),
        "bundleID": BUNDLE_ID,
        "relativePath": path,
        "replacementFilename": path.rsplit("/", 1)[-1],
        "replacementData": data,
    }


def encode_public(project: dict) -> bytes:
    key = secrets.token_bytes(32)
    package_id = project["id"]
    payload = {
        "project": project,
        "replacementDigests": {
            rule["id"]: hashlib.sha256(rule.get("replacementData") or b"").digest()
            for rule in project.get("rules", [])
        },
    }
    plain = plistlib.dumps(payload, fmt=plistlib.FMT_BINARY)
    nonce = secrets.token_bytes(12)
    aad = f"3105PATCH/v{SCHEMA}/payload/{package_id}".encode()
    sealed = nonce + AESGCM(key).encrypt(nonce, plain, aad)
    envelope = {
        "schemaVersion": SCHEMA,
        "packageID": package_id,
        "isPasswordProtected": False,
        "publicContentKey": key,
        "keyFingerprint": hashlib.sha256(key).digest(),
        "encryptedPayload": sealed,
    }
    return MAGIC + plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY)


def write_package(project: dict, out_dir: Path) -> dict:
    data = encode_public(project)
    out_dir.mkdir(parents=True, exist_ok=True)
    destination = out_dir / f"{project['name']}.TRYSTORE"
    destination.write_bytes(data)
    return {
        "package": destination.name,
        "name": project["name"],
        "packageID": project["id"],
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "rules": [
            {
                "bundleID": rule["bundleID"],
                "path": rule["relativePath"],
                "file": rule["replacementFilename"],
                "bytes": len(rule.get("replacementData") or b""),
                "sha256": hashlib.sha256(rule.get("replacementData") or b"").hexdigest(),
            }
            for rule in project.get("rules", [])
        ],
    }


def build_all(out_dir: Path) -> list[dict]:
    entries: list[dict] = []
    for name, source in LIBRARY.items():
        path = RAW / source
        if not path.exists():
            print(f"skip  {name}: missing {path}")
            continue
        project = read_public(path)
        project["name"] = name
        project["updatedAt"] = dt.datetime.utcnow().replace(microsecond=0)
        for rule in project.get("rules", []):
            rule["bundleID"] = BUNDLE_ID
        entries.append(write_package(project, out_dir))
        print(f"pack  {name}  <- {source}")

    for name, folder in INDEXER_PATCHES.items():
        asset = ANTENA / folder / AVATAR_FILE
        if not asset.exists():
            print(f"skip  {name}: missing {asset}")
            continue
        project = make_project(name, [make_rule(AVATAR_PATH, asset.read_bytes())])
        entries.append(write_package(project, out_dir))
        print(f"pack  {name}  <- antena/{folder}")

    for name, folder in SHADER_PATCHES.items():
        asset = SHADERS / folder / SHADER_FILE
        if not asset.exists():
            print(f"skip  {name}: missing {asset}")
            continue
        project = make_project(name, [make_rule(SHADER_PATH, asset.read_bytes())])
        entries.append(write_package(project, out_dir))
        print(f"pack  {name}  <- {folder}/{SHADER_FILE}")

    manifest = out_dir / "manifest.json"
    manifest.write_text(json.dumps(entries, indent=2), encoding="utf-8")
    print(f"\n{len(entries)} packages -> {out_dir}")
    print(f"manifest -> {manifest}")
    return entries


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--source", type=Path)
    parser.add_argument("--asset", type=Path)
    parser.add_argument("--name")
    parser.add_argument("--path", default=AVATAR_PATH)
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args(argv)

    if args.all:
        build_all(args.out)
        return 0
    if not args.name:
        parser.error("--name is required")

    if args.source:
        project = read_public(args.source)
        project["name"] = args.name
        project["updatedAt"] = dt.datetime.utcnow().replace(microsecond=0)
    elif args.asset:
        project = make_project(args.name, [make_rule(args.path, args.asset.read_bytes())])
    else:
        parser.error("one of --all, --source, --asset is required")

    entry = write_package(project, args.out)
    print(json.dumps(entry, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
