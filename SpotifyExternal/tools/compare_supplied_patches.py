#!/usr/bin/env python3
"""Confirm the supplied .3105 files carry the same payloads as the library."""

from __future__ import annotations

import hashlib
import plistlib
import sys
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify_patch_library import MAGIC, PATCHES, open_package  # noqa: E402

SUPPLIED = Path(r"C:\Users\hesju\Downloads")
PAIRS = {
    "pecho.3105": "PECHO",
    "cuello.3105": "CUELLO AIM",
    "drag.3105": "DRAG",
    "balas magicas.3105": "CUELLO BALAS MAGICAS",
}


def payload_digest(raw: bytes) -> str:
    envelope = plistlib.loads(raw[len(MAGIC):])
    version = int(envelope["schemaVersion"])
    package_id = str(envelope["packageID"])
    sealed = envelope["encryptedPayload"]
    aad = f"3105PATCH/v{version}/payload/{package_id}".encode()
    project = plistlib.loads(
        AESGCM(envelope["publicContentKey"]).decrypt(sealed[:12], sealed[12:], aad)
    )["project"]
    return hashlib.sha256(project["rules"][0]["replacementData"]).hexdigest()


def main() -> int:
    failures = 0
    for filename, name in PAIRS.items():
        source = (SUPPLIED / filename).read_bytes()
        supplied = payload_digest(source)
        _, _, project = open_package(PATCHES / f"{name}.TRYSTORE")
        library = hashlib.sha256(project["rules"][0]["replacementData"]).hexdigest()
        verdict = "match" if supplied == library else "DIFFERS"
        if supplied != library:
            failures += 1
        print(f"{filename:<22} {supplied[:16]}  {name:<22} {library[:16]}  {verdict}")
    print(f"\n{len(PAIRS) - failures} of {len(PAIRS)} supplied patches are already in the library")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
