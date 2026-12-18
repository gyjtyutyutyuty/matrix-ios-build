"""Rebuild the seven bundled avatar assetindexer payloads on FF NORMAL stock.

The current FF NORMAL (com.dts.freefireth) stock file is
`assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D`. The seven bundled avatar
packages previously carried old `assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D`
bundles. This script builds each payload again from the typed trees in the
TryStore drop (`trystore-all-basebone`) and applies only the pack's intended
differences to the current stock skeleton:

* aim-bone overrides (`umaBones[8]` male / `umaBones[6]` female normally)
* the ANTENA 500.0 bind-pose scale and slotGroup edits
* CUELLO OB55's female `umaBones[7]` position edit
* PECHO ACTUALIZADO's `umaBones[26]` / `umaBones[23]` bone replacement
* PECHO SIN CABEZA's male `meshData.isMale = 0`

Run: python tools/rebuild_assetindexers.py
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import os
from pathlib import Path

import UnityPy

ROOT = Path(__file__).resolve().parent.parent
STOCK_NAME = "assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D"
MESHES = {"BaseBoneMale": 8, "BaseBoneFemale": 6}

# Output folder under antena/ -> TryStore drop folder.
SOURCES = {
    "pecho": "ANTENA/04 - NORMAL ANTENA PECHO",
    "cuello": "ANTENA/02 - NORMAL ANTENA CUELLO",
    "drag": "ANTENA/03 - NORMAL ANTENA DRAG",
    "magica": "ANTENA/01 - NORMAL ANTENA BALAS",
    "ob55": "OTROS/06 - CUELLO OB55",
    "actualizado": "OTROS/17 - PECHO ACTUALIZADO",
    "sin_cabeza": "OTROS/18 - PECHO SIN CABEZA",
}

OLD_STOCK_NAME = "assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"


def load_stock(path: Path):
    raw = bytearray(path.read_bytes())
    marker = b"2018.4.12f1"
    at = raw.find(marker)
    if at < 0:
        raise SystemExit(f"{path.name}: no version marker")
    raw[at:at + len(marker)] = b"2022.10.1f1"
    return UnityPy.load(bytes(raw))


def mesh_trees(env) -> dict[str, dict]:
    out: dict[str, dict] = {}
    for obj in env.objects:
        try:
            tree = obj.read_typetree()
        except Exception:
            continue
        name = tree.get("meshName")
        if name in MESHES:
            out[name] = tree
    if set(out) != set(MESHES):
        raise SystemExit(f"expected {sorted(MESHES)}, found {sorted(out)}")
    return out


def drop_trees(folder: Path) -> dict[str, dict]:
    rows = json.loads((folder / "assetindexer.objects.json").read_text(encoding="utf-8"))
    out: dict[str, dict] = {}
    for row in rows:
        tree = row.get("tree")
        if isinstance(tree, dict) and tree.get("meshName") in MESHES:
            out[tree["meshName"]] = tree
    if set(out) != set(MESHES):
        raise SystemExit(f"{folder}: expected {sorted(MESHES)}, found {sorted(out)}")
    return out


def strip_nul(name):
    if isinstance(name, str):
        return name.split("\x00", 1)[0]
    return name


def build(stock_path: Path, drop_folder: Path) -> tuple[bytes, dict]:
    stock_env = load_stock(stock_path)
    stock_meshes = mesh_trees(stock_env)
    drop = drop_trees(drop_folder)

    edits = {"bones": [], "isMale": [], "bindEdits": [], "slotGroup": []}

    for obj in stock_env.objects:
        try:
            tree = obj.read_typetree()
        except Exception:
            continue
        name = tree.get("meshName")
        if name not in MESHES:
            continue
        target = drop[name]
        stock_md = tree["meshData"]
        drop_md = target["meshData"]

        stock_bones = stock_md["umaBones"]
        drop_bones = drop_md["umaBones"]
        if len(stock_bones) != len(drop_bones):
            raise SystemExit(f"{drop_folder}: {name} umaBones length {len(drop_bones)} != stock {len(stock_bones)}")
        for index, (stock_bone, drop_bone) in enumerate(zip(stock_bones, drop_bones)):
            if stock_bone == drop_bone:
                continue
            bone = copy.deepcopy(drop_bone)
            bone["name"] = strip_nul(bone.get("name"))
            stock_bones[index] = bone
            edits["bones"].append((name, index, bone.get("name")))

        if "isMale" in drop_md and drop_md["isMale"] != stock_md.get("isMale"):
            stock_md["isMale"] = drop_md["isMale"]
            edits["isMale"].append((name, drop_md["isMale"]))

        stock_poses = stock_md["bindPoses"]
        drop_poses = drop_md["bindPoses"]
        if len(stock_poses) != len(drop_poses):
            raise SystemExit(f"{drop_folder}: {name} bindPoses length mismatch")
        for index, (stock_pose, drop_pose) in enumerate(zip(stock_poses, drop_poses)):
            if stock_pose["e33"] != drop_pose["e33"]:
                stock_pose["e33"] = drop_pose["e33"]
                edits["bindEdits"].append((name, index, drop_pose["e33"]))

        if "slotGroup" in target and tree.get("slotGroup") != target.get("slotGroup"):
            tree["slotGroup"] = target["slotGroup"]
            edits["slotGroup"].append((name, target["slotGroup"]))

        obj.save_typetree(tree)

    bundle = stock_env.file.save(packer="lz4")

    # Reopen and verify every applied difference survived serialization.
    check = UnityPy.load(bundle)
    checked = mesh_trees(check)
    for name, index, _ in edits["bones"]:
        want = copy.deepcopy(drop[name]["meshData"]["umaBones"][index])
        want["name"] = strip_nul(want.get("name"))
        if checked[name]["meshData"]["umaBones"][index] != want:
            raise SystemExit(f"{drop_folder}: bone mismatch on reopen {name}[{index}]")
    for name, value in edits["isMale"]:
        if checked[name]["meshData"]["isMale"] != value:
            raise SystemExit(f"{drop_folder}: isMale mismatch on reopen {name}")
    for name, index, value in edits["bindEdits"]:
        if checked[name]["meshData"]["bindPoses"][index]["e33"] != value:
            raise SystemExit(f"{drop_folder}: bind pose mismatch on reopen {name}[{index}]")
    for name, value in edits["slotGroup"]:
        if checked[name].get("slotGroup") != value:
            raise SystemExit(f"{drop_folder}: slotGroup mismatch on reopen {name}")

    return bundle, edits


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--stock",
        type=Path,
        default=Path(os.environ.get("GH_AVATAR_STOCK", Path.home() / "Downloads" / STOCK_NAME)),
    )
    parser.add_argument(
        "--drop",
        type=Path,
        default=Path(os.environ.get("GH_DROP", ROOT.parent / "trystore-all-basebone")),
    )
    parser.add_argument("--out", type=Path, default=ROOT / "antena")
    args = parser.parse_args()

    if not args.stock.is_file():
        raise SystemExit(f"missing stock: {args.stock}")

    for folder_name, rel in SOURCES.items():
        drop_folder = args.drop / rel
        if not (drop_folder / "assetindexer.objects.json").is_file():
            raise SystemExit(f"missing drop tree: {drop_folder}")
        bundle, edits = build(args.stock, drop_folder)
        folder = args.out / folder_name
        folder.mkdir(parents=True, exist_ok=True)
        old = folder / OLD_STOCK_NAME
        if old.exists():
            old.unlink()
        destination = folder / STOCK_NAME
        destination.write_bytes(bundle)
        print(
            f"{folder_name:12s} {len(bundle):6d} bytes {hashlib.sha256(bundle).hexdigest()[:12]} "
            f"bones={[(n[8:], i, b) for n, i, b in edits['bones']]} "
            f"bind={len(edits['bindEdits'])} isMale={edits['isMale']} slotGroup={edits['slotGroup']}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
