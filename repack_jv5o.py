"""Rebuild every aim package against the current JV5o assetindexer.

The current Free Fire MAX 2.135.1 asset is
`assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D`. Every aim rule must write that
file under `com.dts.freefiremax` only.

The original 2.135.1 bundle supplies the 24-object skeleton. Loadout and
legacy packages keep the same bone override, but only the mesh object trees
are changed, never the wrapper/metadata of the old U6Zf or YJ bundles.

Sources:
  * head: OTROS/11 - HEAD mesh trees, whose umaBones[8] / [6] carry the
    bone_Head override at (-0.15662, 0, 0).
  * neck: OTROS/15 - NECK mesh trees, whose umaBones[8] / [6] carry the
    bone_Head override at (-0.14370, -0.01020, -0.00076).
  * drag/pecho: already valid current JV5o packages from NORMAL/03 - NORMAL DRAG
    and NORMAL/04 - NORMAL PECHO; validated in place.
  * legacy packages: their YJ payload supplies the bone override, which is
    re-applied to the current JV5o skeleton and repointed to the JV5o path.
"""

from __future__ import annotations

import copy
import hashlib
import json
import os
import plistlib
import re
import struct
import sys
from pathlib import Path

import lz4.block
import UnityPy

from unityfs_reader import extract_nodes, read_header, serialized_file
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
DOWNLOADS = ROOT.parent
PKGDIR = ROOT / "apple-store" / "patches" / "aim"
DUMP = DOWNLOADS / "trystore-all-basebone"
CATALOG = PKGDIR / "catalog.json"
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"

MAGIC = b"3105PATCH\x00"
NEW_NAME = "assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D"
NEW_PATH = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/" + NEW_NAME
NODE_PATH = b"CAB-5c944700d27cfde7fcdedefb5e98ad87"
STAMP = "2026-12-16T17:15:00.000Z"
TOTAL_SIZE = 46720
BONE_SLOTS = {"BaseBoneMale": 8, "BaseBoneFemale": 6}

ORIGINAL_JV5O_CANDIDATES = (
    DOWNLOADS / "ffmax2135_assetindexer.decompressed",
    ROOT / "work" / "live_F2eM_decompressed.bin",
)

LOADOUT = {
    "head.NEXIUM": "OTROS/11 - HEAD",
    "neck.NEXIUM": "OTROS/15 - NECK",
    "drag.NEXIUM": "NORMAL/03 - NORMAL DRAG",
    "pecho.NEXIUM": "NORMAL/04 - NORMAL PECHO",
}
CURRENT_ALREADY = {"neck.NEXIUM", "drag.NEXIUM", "pecho.NEXIUM"}
LEGACY = ("pecho3105.NEXIUM", "cuello3105.NEXIUM", "cuello-drag.NEXIUM")


def original_jv5o() -> bytes:
    for path in ORIGINAL_JV5O_CANDIDATES:
        if path.exists() and path.stat().st_size == TOTAL_SIZE:
            return path.read_bytes()
    raise SystemExit("original current JV5o assetindexer not found")


def decode(raw: bytes):
    env = plistlib.loads(raw[len(MAGIC):])
    schema = int(env["schemaVersion"])
    pid = str(env["packageID"])
    aad = f"3105PATCH/v{schema}/payload/{pid.upper()}".encode()
    plain = AESGCM(env["publicContentKey"]).decrypt(
        env["encryptedPayload"][:12], env["encryptedPayload"][12:], aad
    )
    return env, aad, plistlib.loads(plain)


def encode(env, aad, doc):
    plain = plistlib.dumps(doc, fmt=plistlib.FMT_BINARY, sort_keys=False)
    nonce = os.urandom(12)
    env = dict(env)
    env["encryptedPayload"] = nonce + AESGCM(env["publicContentKey"]).encrypt(nonce, plain, aad)
    return MAGIC + plistlib.dumps(env, fmt=plistlib.FMT_BINARY, sort_keys=False)


def parse_bundle_payload(data: bytes, label: str) -> bytes:
    header = read_header(data)
    if header["size"] != len(data) or len(data) != TOTAL_SIZE:
        raise SystemExit(f"{label}: bundle size {len(data)}/header {header['size']}, want {TOTAL_SIZE}")
    nodes = extract_nodes(data)
    try:
        return nodes[NODE_PATH.decode()]
    except KeyError:
        raise SystemExit(f"{label}: no {NODE_PATH.decode()} node")


def wrap_bundle(cab: bytes) -> bytes:
    if len(cab) > TOTAL_SIZE - 128:
        raise SystemExit(f"cab too large: {len(cab)}")
    info = bytearray(16)
    info += struct.pack(">i", 1)
    info += struct.pack(">IIH", len(cab), len(cab), 0)
    info += struct.pack(">i", 1)
    info += struct.pack(">qqI", 0, len(cab), 4)
    info += NODE_PATH + b"\x00"
    info_c = lz4.block.compress(bytes(info), mode="high_compression", store_size=False)

    out = bytearray()
    out += b"UnityFS\x00" + struct.pack(">I", 8)
    out += b"5.x.x\x00" + b"2018.4.12f1\x00"
    out += struct.pack(">q", TOTAL_SIZE)
    out += struct.pack(">II", len(info_c), len(info))
    out += struct.pack(">I", 0x243)
    out += b"\x00" * (64 - len(out))
    out += info_c
    out += b"\x00" * (128 - len(out))
    out += cab
    out += b"\x00" * (TOTAL_SIZE - len(out))
    if len(out) != TOTAL_SIZE:
        raise SystemExit(f"bundle size drift: {len(out)} != {TOTAL_SIZE}")
    return bytes(out)


def bundle_mesh_trees(data: bytes):
    env = UnityPy.load(data)
    out = {}
    for obj in env.objects:
        try:
            tree = obj.read_typetree()
        except Exception:
            continue
        name = tree.get("meshName")
        if name in BONE_SLOTS:
            out[name] = tree
    return out


def target_bones_from_trees(trees: dict[str, dict]) -> dict[str, dict]:
    out = {}
    for name, slot in BONE_SLOTS.items():
        if name not in trees:
            raise SystemExit(f"missing {name}")
        bone = copy.deepcopy(trees[name]["meshData"]["umaBones"][slot])
        if isinstance(bone.get("name"), str):
            # The legacy CUELLO3105 package carries NUL padding in the bone name.
            bone["name"] = bone["name"].split("\x00", 1)[0]
        out[name] = bone
    return out


def target_bones_from_json(path: Path) -> dict[str, dict]:
    rows = json.loads(path.read_text(encoding="utf-8"))
    trees = {}
    for row in rows:
        tree = row.get("tree") or {}
        if tree.get("meshName") in BONE_SLOTS:
            trees[tree["meshName"]] = tree
    return target_bones_from_trees(trees)


def build_payload(original_cab: bytes, bones: dict[str, dict]) -> bytes:
    env = UnityPy.load(original_cab)
    applied = 0
    for obj in env.objects:
        try:
            tree = obj.read_typetree()
        except Exception:
            continue
        name = tree.get("meshName")
        if name not in BONE_SLOTS:
            continue
        tree["meshData"]["umaBones"][BONE_SLOTS[name]] = copy.deepcopy(bones[name])
        obj.save_typetree(tree)
        applied += 1
    if applied != len(BONE_SLOTS):
        raise SystemExit(f"expected {len(BONE_SLOTS)} mesh trees, applied {applied}")
    return wrap_bundle(env.file.save())


def mutate_package(package: str, payload: bytes) -> dict:
    path = PKGDIR / package
    env, aad, doc = decode(path.read_bytes())
    project = doc["project"]
    rules = project.get("rules") or []
    if len(rules) != 1:
        raise SystemExit(f"{package}: expected 1 rule, found {len(rules)}")
    rule = rules[0]
    rule["bundleID"] = "com.dts.freefiremax"
    rule["relativePath"] = NEW_PATH
    rule["replacementFilename"] = NEW_NAME
    rule["replacementData"] = payload
    project["rules"] = [rule]
    doc["replacementDigests"] = {rule["id"]: hashlib.sha256(payload).digest()}
    project["bundleIdentifiers"] = ["com.dts.freefiremax"]
    project["directories"] = [
        d for d in (project.get("directories") or []) if d.get("bundleID") == "com.dts.freefiremax"
    ]
    out = encode(env, aad, doc)
    path.write_bytes(out)
    return {
        "package": package,
        "size": len(out),
        "sha256": hashlib.sha256(out).hexdigest(),
        "payload": len(payload),
        "payload_sha256": hashlib.sha256(payload).hexdigest(),
    }


def main() -> None:
    original = original_jv5o()
    original_cab = parse_bundle_payload(original, "original JV5o")
    original_meshes = bundle_mesh_trees(original_cab)

    changed: dict[str, dict] = {}

    # Loadout packages: rebuild HEAD and NECK from their authentic bone data.
    # DRAG/PECHO are already current JV5o artifacts and are validated below,
    # not rewritten.
    for pkg in ("head.NEXIUM", "neck.NEXIUM"):
        source = DUMP / LOADOUT[pkg] / "assetindexer.objects.json"
        payload = build_payload(original_cab, target_bones_from_json(source))
        changed[pkg] = mutate_package(pkg, payload)
        print(
            f"{pkg:<14} rebuilt  {changed[pkg]['size']:>6} B  "
            f"{changed[pkg]['sha256'][:16]}  payload {changed[pkg]['payload']}"
        )

    for pkg in ("drag.NEXIUM", "pecho.NEXIUM"):
        env, _, doc = decode((PKGDIR / pkg).read_bytes())
        rule = doc["project"]["rules"][0]
        data = rule["replacementData"]
        if rule["relativePath"] != NEW_PATH or rule["bundleID"] != "com.dts.freefiremax":
            raise SystemExit(f"{pkg}: stale rule path/bundle")
        cab = parse_bundle_payload(data, pkg)
        meshes = bundle_mesh_trees(cab)
        changed_slots = []
        for name, slot in BONE_SLOTS.items():
            if meshes[name]["meshData"]["umaBones"][slot] != original_meshes[name]["meshData"]["umaBones"][slot]:
                changed_slots.append(name)
        if len(changed_slots) != len(BONE_SLOTS):
            raise SystemExit(f"{pkg}: expected both mesh overrides, got {changed_slots}")
        print(f"{pkg:<14} kept     {len(data):>6} B  {hashlib.sha256(data).hexdigest()[:16]}  payload {len(cab)}")

    # Legacy packages: take the bone override from the old YJ payload and apply
    # it to the current JV5o skeleton. This preserves the original pose intent
    # while removing the absent YJ path.
    for pkg in LEGACY:
        env, _, doc = decode((PKGDIR / pkg).read_bytes())
        old_rule = doc["project"]["rules"][0]
        old_payload = old_rule["replacementData"]
        old_cab = serialized_file(old_payload)
        old_bones = target_bones_from_trees(bundle_mesh_trees(old_cab))
        new_payload = build_payload(original_cab, old_bones)
        changed[pkg] = mutate_package(pkg, new_payload)
        print(
            f"{pkg:<14} repointed {changed[pkg]['size']:>6} B  "
            f"{changed[pkg]['sha256'][:16]}  payload {changed[pkg]['payload']}"
        )

    # Verify every package now says JV5o / com.dts.freefiremax.
    for item in json.loads(CATALOG.read_text(encoding="utf-8"))["patches"]:
        _, _, doc = decode((PKGDIR / item["file"]).read_bytes())
        project = doc["project"]
        rules = project["rules"]
        bundles = set(project.get("bundleIdentifiers") or [])
        for rule in rules:
            bundles.add(rule["bundleID"])
        for directory in project.get("directories") or []:
            bundles.add(directory["bundleID"])
        if not bundles or bundles != {"com.dts.freefiremax"}:
            raise SystemExit(f"{item['file']}: bundle identifiers {sorted(bundles)}")
        if item["group"] in {"loadout", "legacy"}:
            for rule in rules:
                if rule["bundleID"] != "com.dts.freefiremax":
                    raise SystemExit(f"{item['file']}: non-MAX rule bundle")
                if rule["relativePath"] != NEW_PATH or rule["replacementFilename"] != NEW_NAME:
                    raise SystemExit(f"{item['file']}: stale path {rule['relativePath']}")
                data = rule["replacementData"]
                if len(data) != TOTAL_SIZE:
                    raise SystemExit(f"{item['file']}: payload size {len(data)}")
                cab = parse_bundle_payload(data, item["file"])
                meshes = bundle_mesh_trees(cab)
                for mesh in BONE_SLOTS:
                    if len(meshes[mesh]["meshData"]["umaBones"]) != (48 if mesh == "BaseBoneMale" else 43):
                        raise SystemExit(f"{item['file']}: {mesh} bone count drift")

    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    for item in catalog["patches"]:
        if item["file"] in changed:
            blob = (PKGDIR / item["file"]).read_bytes()
            item["size"] = len(blob)
            item["sha256"] = hashlib.sha256(blob).hexdigest()
            item["version"] = STAMP
    CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")

    source = CONTENT.read_text(encoding="utf-8")
    for item in catalog["patches"]:
        pattern = re.compile(
            r'(id: "%s",.*?size: )\d+(,\s*\n\s*sha256: ")[0-9a-f]{64}(",\s*\n\s*packageID: "[^"]+",.*?version: ")[^"]+(")'
            % re.escape(item["id"]),
            re.S,
        )
        source, count = pattern.subn(
            lambda m: f"{m.group(1)}{item['size']}{m.group(2)}{item['sha256']}{m.group(3)}{item['version']}{m.group(4)}",
            source,
        )
        if count != 1:
            raise SystemExit(f"ContentData pin update for {item['id']} matched {count} times")
    CONTENT.write_text(source, encoding="utf-8", newline="\n")
    print("catalog + pins updated")


if __name__ == "__main__":
    main()
