"""Build the Panther patch index from the local .3105 packages.

The Panther build (3105 1.1.1) parses packages as:

    3105PATCH\\0 || binary-plist Envelope

Envelope fields used here: schemaVersion, packageID, isPasswordProtected,
publicContentKey, keyFingerprint, encryptedPayload.

Payload is a binary plist: { project: PatchProject, replacementDigests: {uuid: sha256} }
sealed with AES-GCM, AAD = "3105PATCH/v<version>/payload/<packageID>".

This script only inspects. It never rewrites a package: the packages are
served byte for byte, so the digests the app verifies stay untouched.
"""

from __future__ import annotations

import hashlib
import json
import plistlib
import sys
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

MAGIC = b"3105PATCH\0"
ROOT = Path(r"C:\Users\hesju\Downloads\GREGG HACK")
PATCH_DIR = ROOT / "3105-3105api" / "patches"
OUT = ROOT / "trystore-build" / "cloudflare" / "panther-index.json"

# Display overrides keyed by source file name. Anything not listed keeps the
# name stored inside the package.
PRESENTATION = {
    "aimdragneckyholoaypbyseniorios.3105": ("Dragneck + Holo", "aim"),
    "Pechoyhologramaspyabyseniorios.3105": ("Pecho + Holo", "visual"),
    "BALAS - HOLOGRAMAS - By SRiOS.3105": ("Balas + Holo", "visual"),
    "PECHODESIMULADO.3105": ("Pecho Desimulado", "visual"),
    "HSNEWALTO.3105": ("HS Alto", "visual"),
    "NormalDragAntena-2.3105": ("Normal Drag Antena", "aim"),
    "DRAGMAX-2.3105": ("Drag Max", "aim"),
}


def read_package(path: Path) -> dict:
    raw = path.read_bytes()
    if raw[:len(MAGIC)] != MAGIC:
        raise ValueError(f"{path.name}: bad magic")
    envelope = plistlib.loads(raw[len(MAGIC):])
    key = envelope.get("publicContentKey")
    if not key or len(key) != 32:
        raise ValueError(f"{path.name}: password protected, cannot inspect")
    package_id = envelope["packageID"]
    version = int(envelope["schemaVersion"])
    aad = f"3105PATCH/v{version}/payload/{package_id}".encode()
    sealed = envelope["encryptedPayload"]
    plain = AESGCM(key).decrypt(sealed[:12], sealed[12:], aad)
    payload = plistlib.loads(plain)
    project = payload["project"]
    return {
        "path": path,
        "sha256": hashlib.sha256(raw).hexdigest(),
        "size": len(raw),
        "packageID": package_id,
        "schemaVersion": version,
        "project": project,
        "digests": payload.get("replacementDigests", {}),
    }


def main() -> int:
    entries = []
    for path in sorted(PATCH_DIR.glob("*.3105")):
        info = read_package(path)
        project = info["project"]
        bundles = sorted({rule["bundleID"] for rule in project.get("rules", [])})
        name, category = PRESENTATION.get(path.name, (project.get("name", path.stem), "patch"))
        entries.append(
            {
                "id": info["packageID"].lower(),
                "name": name,
                "description": f"{project.get('name', name)} · {', '.join(bundles) or 'sin bundle'}",
                "version": info["schemaVersion"],
                "category": category,
                "file": path.name,
                "size": info["size"],
                "sha256": info["sha256"],
                "bundles": bundles,
                "rules": len(project.get("rules", [])),
            }
        )

    index = {"schema": 1, "patches": entries}
    OUT.write_text(json.dumps(index, indent=2, ensure_ascii=False), encoding="utf-8")

    for entry in entries:
        print(f"{entry['id']}  {entry['size']:>8}  {entry['name'][:26]:26}  {entry['sha256'][:16]}")
    print(f"\nindex written: {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
