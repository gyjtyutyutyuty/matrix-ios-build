"""Build the four ANTENA packages from the NORMAL/ANTENA JV5o dumps.

Each package clones the HEAD envelope/project (same content key, same
directory list, MAX-only bundle) with a fresh packageID and rule id, and
carries the ANTENA JV5o assetindexer as its single rule.
"""

import hashlib
import json
import os
import plistlib
import re
import sys
import uuid
from datetime import datetime
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.path.insert(0, r"C:\Users\hesju\Downloads\Jvztxn")
import repack_jv5o as R

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
PKGDIR = ROOT / "apple-store" / "patches" / "aim"
DUMP = Path(r"C:\Users\hesju\Downloads\trystore-all-basebone\ANTENA")
CATALOG = PKGDIR / "catalog.json"
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"
MAGIC = b"3105PATCH\x00"
NEW_NAME = "assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D"
NEW_PATH = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/" + NEW_NAME
STAMP = "2026-12-17T00:00:00.000Z"

SPEC = [
    ("antena-balas", "ANTENA BALAS", "Antena · balas", "Variante ANTENA del paquete BALAS.",
     "01 - NORMAL ANTENA BALAS", 5),
    ("antena-cuello", "ANTENA CUELLO", "Antena · cuello", "Variante ANTENA del paquete CUELLO.",
     "02 - NORMAL ANTENA CUELLO", 6),
    ("antena-drag", "ANTENA DRAG", "Antena · arrastre", "Variante ANTENA del paquete DRAG.",
     "03 - NORMAL ANTENA DRAG", 7),
    ("antena-pecho", "ANTENA PECHO", "Antena · pecho", "Variante ANTENA del paquete PECHO.",
     "04 - NORMAL ANTENA PECHO", 8),
]


def main() -> None:
    original_cab = R.parse_bundle_payload(R.original_jv5o(), "original JV5o")
    original_meshes = R.bundle_mesh_trees(original_cab)

    # Clone HEAD's envelope and project.
    head_env, head_aad, head_doc = R.decode((PKGDIR / "head.NEXIUM").read_bytes())
    head_project = head_doc["project"]
    print("head env", {k: (v if not isinstance(v, bytes) else len(v)) for k, v in head_env.items()})

    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    now = datetime.now()

    for patch_id, name, subtitle, detail, folder, order in SPEC:
        source = DUMP / folder / NEW_NAME
        payload = source.read_bytes()
        if patch_id == "antena-cuello":
            # Ship the authentic NECK bone override (-0.14370) on the ANTENA
            # skeleton/bind poses; the ANTENA/02 dump carries CUELLO AIM.
            neck_json = DUMP.parent / "OTROS" / "15 - NECK" / "assetindexer.objects.json"
            payload = R.build_payload(
                R.parse_bundle_payload(payload, folder),
                R.target_bones_from_json(neck_json),
            )
        if len(payload) != R.TOTAL_SIZE:
            raise SystemExit(f"{folder}: payload size {len(payload)}")
        cab = R.parse_bundle_payload(payload, folder)
        meshes = R.bundle_mesh_trees(cab)
        diffs = []
        for mesh, slot in R.BONE_SLOTS.items():
            if len(meshes[mesh]["meshData"]["umaBones"]) != (48 if mesh == "BaseBoneMale" else 43):
                raise SystemExit(f"{folder}: {mesh} bone count drift")
            if meshes[mesh]["meshData"]["umaBones"][slot] != original_meshes[mesh]["meshData"]["umaBones"][slot]:
                diffs.append(mesh)
        if len(diffs) != len(R.BONE_SLOTS):
            raise SystemExit(f"{folder}: override missing on {set(R.BONE_SLOTS) - set(diffs)}")

        package_id = str(uuid.uuid4()).upper()
        rule_id = str(uuid.uuid4()).upper()
        doc = {
            "project": {
                "id": package_id,
                "name": name,
                "createdAt": now,
                "updatedAt": now,
                "bundleIdentifiers": ["com.dts.freefiremax"],
                "directories": [
                    d for d in (head_project.get("directories") or [])
                    if d.get("bundleID") == "com.dts.freefiremax"
                ],
                "rules": [{
                    "id": rule_id,
                    "bundleID": "com.dts.freefiremax",
                    "relativePath": NEW_PATH,
                    "replacementFilename": NEW_NAME,
                    "replacementData": payload,
                }],
            },
            "replacementDigests": {rule_id: hashlib.sha256(payload).digest()},
        }
        env = dict(head_env)
        env["packageID"] = package_id
        plain = plistlib.dumps(doc, fmt=plistlib.FMT_BINARY, sort_keys=False)
        nonce = os.urandom(12)
        aad = f"3105PATCH/v{int(env['schemaVersion'])}/payload/{package_id}".encode()
        env["encryptedPayload"] = nonce + AESGCM(env["publicContentKey"]).encrypt(nonce, plain, aad)
        blob = MAGIC + plistlib.dumps(env, fmt=plistlib.FMT_BINARY, sort_keys=False)
        path = PKGDIR / f"{patch_id}.NEXIUM"
        path.write_bytes(blob)
        sha = hashlib.sha256(blob).hexdigest()
        print(f"{patch_id:14} {len(blob):>6} B  {sha[:16]}  payload {len(payload)}  {hashlib.sha256(payload).hexdigest()[:16]}")

        entry = {
            "id": patch_id,
            "name": name,
            "project": name,
            "subtitle": subtitle,
            "detail": detail,
            "group": "loadout",
            "badge": "ANTENA",
            "file": f"{patch_id}.NEXIUM",
            "size": len(blob),
            "sha256": sha,
            "packageID": package_id,
            "target": "Free Fire MAX",
            "bundle": "com.dts.freefiremax",
            "version": STAMP,
            "order": order,
            "download": f"patches/aim/{patch_id}.NEXIUM",
        }
        existing = next((p for p in catalog["patches"] if p["id"] == patch_id), None)
        if existing:
            existing.update(entry)
        else:
            catalog["patches"].append(entry)

    # Re-number so the new loadout packages sit before the legacy/holo ones.
    order = 1
    for item in catalog["patches"]:
        item["order"] = order
        order += 1
    catalog["updatedAt"] = STAMP
    CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")

    # ContentData: insert the four AimPatch entries after `pecho` and renumber.
    source_text = CONTENT.read_text(encoding="utf-8")
    anchors = {}
    for pid in ("head", "neck", "drag", "pecho", "antena-balas", "antena-cuello", "antena-drag", "antena-pecho"):
        match = re.search(r'id: "%s",' % re.escape(pid), source_text)
        if not match:
            raise SystemExit(f"ContentData missing {pid}")
        anchors[pid] = match.start()
    print("anchors ok")
    print("catalog updated; now patch ContentData via separate step")


if __name__ == "__main__":
    main()
