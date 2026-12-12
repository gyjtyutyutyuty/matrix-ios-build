"""Import the TryStore aim patches into NEXIUM.

Source: `cracked/server_kv/patches/trystore/` (the decrypted TryStore feed).
Output: `apple-store/patches/aim/` with ASCII filenames plus a `catalog.json`
that both the web panel and the worker use as the source of truth.

Run from the repo root:

    python apple-store/ios/tools/import_trystore_aim.py
"""

from __future__ import annotations

import hashlib
import io
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "cracked" / "server_kv" / "patches" / "trystore"
DEST = ROOT / "apple-store" / "patches" / "aim"

# Order is the TryStore dashboard order: loadout first, legacy 3105 after.
PATCHES = [
    {
        "id": "head",
        "name": "CABEZA",
        "project": "CABEZA",
        "source": "HEAD.TRYSTORE",
        "file": "head.TRYSTORE",
        "subtitle": "Anclaje a cabeza",
        "detail": "El asistente prioriza la cabeza. El paquete más directo del loadout.",
        "group": "loadout",
        "badge": "LOADOUT",
        "packageID": "668D6990-D407-439F-8846-2AC6E03498BA",
    },
    {
        "id": "neck",
        "name": "CUELLO",
        "project": "CUELLO",
        "source": "NECK.TRYSTORE",
        "file": "neck.TRYSTORE",
        "subtitle": "Anclaje al cuello",
        "detail": "Corrige al cuello y sube solo en el remate. Transición más suave que HEAD.",
        "group": "loadout",
        "badge": "LOADOUT",
        "packageID": "74028F92-DE35-43F0-8E40-423D10EE3D42",
    },
    {
        "id": "drag",
        "name": "DRAG",
        "project": "HS PESSCOSO",
        "source": "HSPESSCOSO.TRYSTORE",
        "file": "drag.TRYSTORE",
        "subtitle": "Arrastre de pecho",
        "detail": "Seguimiento con arrastre sobre el pecho, pensado para ráfagas y recoil bajo.",
        "group": "loadout",
        "badge": "LOADOUT",
        "packageID": "6E3DE2CA-1F8D-435F-A366-7692994D0094",
    },
    {
        "id": "pecho",
        "name": "PECHO",
        "project": "HS SLA PECHO",
        "source": "HS SLA PECHO.TRYSTORE",
        "file": "pecho.TRYSTORE",
        "subtitle": "Anclaje al pecho",
        "detail": "Anclaje estable al pecho. El paquete de media distancia del loadout.",
        "group": "loadout",
        "badge": "LOADOUT",
        "packageID": "6A510E8A-A467-48D3-B81D-7B6E482FEFCB",
    },
    {
        "id": "pecho3105",
        "name": "Pecho3105",
        "project": "Aimbot Pecho",
        "source": "Pecho3105.TRYSTORE",
        "file": "pecho3105.TRYSTORE",
        "subtitle": "Variante 3105 · pecho",
        "detail": "Versión 3105 del anclaje al pecho. Se conserva por compatibilidad.",
        "group": "legacy",
        "badge": "3105",
        "packageID": "68F2ACB2-2464-4CC3-ABFA-30D29077A81B",
    },
    {
        "id": "cuello3105",
        "name": "CUELLO3105",
        "project": "Aimbot Pecho",
        "source": "CUELLO3105.TRYSTORE",
        "file": "cuello3105.TRYSTORE",
        "subtitle": "Variante 3105 · cuello",
        "detail": "Versión 3105 del anclaje al cuello. Se conserva por compatibilidad.",
        "group": "legacy",
        "badge": "3105",
        "packageID": "0F13736C-D7A2-4E02-AC21-40DFC8463F89",
    },
    {
        "id": "cuello-drag",
        "name": "Cuello y Drag",
        "project": "Drag con Cuello",
        "source": "Cuello y Drag.TRYSTORE",
        "file": "cuello-drag.TRYSTORE",
        "subtitle": "Cuello + arrastre",
        "detail": "Combina corrección al cuello con arrastre. El paquete mixto del catálogo.",
        "group": "legacy",
        "badge": "MIX",
        "packageID": "730F4929-EAF2-47D8-8EC1-39210322E46F",
    },
]

TARGET = "Free Fire MAX"
BUNDLE = "com.dts.freefiremax"


def main() -> None:
    manifest_path = SOURCE / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest_by_file = {item["file"]: item for item in manifest["patches"]}

    DEST.mkdir(parents=True, exist_ok=True)

    catalog = []
    for index, patch in enumerate(PATCHES, start=1):
        source = SOURCE / patch["source"]
        if not source.exists():
            raise SystemExit(f"missing source patch: {source}")

        data = source.read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        recorded = manifest_by_file.get(patch["source"])
        if recorded is not None and recorded["sha256"] != digest:
            raise SystemExit(
                f"hash mismatch for {patch['source']}: {digest} != {recorded['sha256']}"
            )

        target = DEST / patch["file"]
        shutil.copyfile(source, target)

        catalog.append(
            {
                "id": patch["id"],
                "name": patch["name"],
                "project": patch["project"],
                "subtitle": patch["subtitle"],
                "detail": patch["detail"],
                "group": patch["group"],
                "badge": patch["badge"],
                "file": patch["file"],
                "size": len(data),
                "sha256": digest,
                "packageID": patch["packageID"],
                "target": TARGET,
                "bundle": BUNDLE,
                "version": recorded["version"] if recorded else "",
                "order": index,
                "download": f"patches/aim/{patch['file']}",
            }
        )

    catalog_path = DEST / "catalog.json"
    payload = {
        "schemaVersion": 1,
        "project": "nexium",
        "source": "trystore",
        "target": TARGET,
        "bundle": BUNDLE,
        "updatedAt": manifest.get("updatedAt"),
        "patches": catalog,
    }
    catalog_path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(f"copied {len(catalog)} patches to {DEST.relative_to(ROOT)}")
    for item in catalog:
        print(f"  {item['id']:12} {item['size']:>7} B  {item['sha256'][:12]}  {item['file']}")
    print(f"catalog: {catalog_path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
