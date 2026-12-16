"""Port the project's HOLO BLUE shader objects into the new FF MAX shader bundle.

Source of the holo effect: the two shader path IDs inside the current
holo-blue.NEXIUM payload (the trees with _FlameColor/_AuraColor). Target: the
new game bundle `shaders.LJHS8Eq~2BbINXb70pCKJXKATCqWI~3D`, repacked with LZMA
blocks exactly like the trystore v2 pipeline does.

Writes the updated bundle to ffmax-holo-blue/shaders.LJHS8Eq... and prints the
sha256 for the packaging step.
"""

import hashlib
import json
import os
import plistlib
import struct
import sys
from pathlib import Path

import lzma

import UnityPy
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.path.insert(0, r"C:\Users\hesju\Downloads\Jvztxn")
import unityfs_reader as U

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
BASE = Path(r"C:\Users\hesju\Downloads\shaders.LJHS8Eq~2BbINXb70pCKJXKATCqWI~3D")
PACKAGE = ROOT / "apple-store" / "patches" / "aim" / "holo-blue.NEXIUM"
OUT = ROOT / "ffmax-holo-blue"
NAME = BASE.name
TARGETS = ("-3333330928057165289", "3504935391519681939")
BLOCK = 0x20000
MAGIC = b"3105PATCH\x00"

sys.stdout.reconfigure(encoding="utf-8")


def tree_hash(tree):
    return hashlib.sha256(json.dumps(tree, sort_keys=True, default=str).encode()).hexdigest()


def lzma_blob(data: bytes) -> bytes:
    filters = [{"id": lzma.FILTER_LZMA1, "dict_size": 0x00800000, "lc": 3, "lp": 0, "pb": 2}]
    return b"\x5d" + struct.pack("<I", 0x00800000) + lzma.compress(
        data, format=lzma.FORMAT_RAW, filters=filters
    )


def wrap_lzma(cab: bytes, node_name: str) -> bytes:
    blocks = []
    for start in range(0, len(cab), BLOCK):
        chunk = cab[start:start + BLOCK]
        blocks.append((len(chunk), lzma_blob(chunk)))
    info = bytearray(b"\x00" * 16)
    info += struct.pack(">i", len(blocks))
    for usize, comp in blocks:
        info += struct.pack(">IIH", usize, len(comp), 1)
    info += struct.pack(">i", 1)
    info += struct.pack(">qqI", 0, len(cab), 4)
    info += node_name.encode() + b"\x00"
    info_comp = lzma_blob(bytes(info))

    head = bytearray()
    head += b"UnityFS\x00" + struct.pack(">I", 8) + b"5.x.x\x00" + b"2018.4.12f1\x00"
    head += b"\x00" * 8 + struct.pack(">II", len(info_comp), len(info))
    head += struct.pack(">I", 0x41)
    while len(head) % 16:
        head += b"\x00"
    body = bytes(head) + info_comp + b"".join(comp for _u, comp in blocks)
    return body[:30] + struct.pack(">q", len(body)) + body[38:]


def open_package(path: Path):
    raw = path.read_bytes()
    env = plistlib.loads(raw[len(MAGIC):])
    schema = int(env["schemaVersion"])
    pid = str(env["packageID"])
    key = env["publicContentKey"]
    aad = f"3105PATCH/v{schema}/payload/{pid.upper()}".encode()
    plain = AESGCM(key).decrypt(env["encryptedPayload"][:12], env["encryptedPayload"][12:], aad)
    return env, plistlib.loads(plain)


def main() -> None:
    env, doc = open_package(PACKAGE)
    source = doc["project"]["rules"][0]["replacementData"]
    source_env = UnityPy.load(U.serialized_file(source))
    trees = {}
    for obj in source_env.objects:
        if obj.type.name == "Shader" and str(obj.path_id) in TARGETS:
            trees[str(obj.path_id)] = obj.read_typetree()
    missing = [pid for pid in TARGETS if pid not in trees]
    if missing:
        raise SystemExit(f"holo blue source misses {missing}")
    print("source holo trees:", {pid: tree_hash(t)[:12] for pid, t in trees.items()})

    base_bytes = BASE.read_bytes()
    base_cab = U.serialized_file(base_bytes)
    node_name = next(k for k in U.extract_nodes(base_bytes) if k.startswith("CAB-"))
    base_env = UnityPy.load(base_cab)
    base_hashes = {o.path_id: hashlib.sha256(o.get_raw_data()).hexdigest() for o in base_env.objects}
    print(f"base: {len(base_hashes)} objects, node {node_name}")

    work = UnityPy.load(base_cab)
    replaced = []
    for obj in work.objects:
        if obj.type.name != "Shader":
            continue
        tree = trees.get(str(obj.path_id))
        if tree is not None:
            obj.save_typetree(tree)
            replaced.append(obj.path_id)

    bundle = wrap_lzma(work.file.save(), node_name)
    header = U.read_header(bundle)
    if header["flags"] & 0x3F != 1:
        raise SystemExit(f"not LZMA: flags=0x{header['flags']:x}")

    check_env = UnityPy.load(U.serialized_file(bundle))
    check_hashes = {o.path_id: hashlib.sha256(o.get_raw_data()).hexdigest() for o in check_env.objects}
    changed = sorted({pid for pid in base_hashes if base_hashes[pid] != check_hashes.get(pid)})
    expected = sorted(replaced)
    if sorted(check_hashes) != sorted(base_hashes) or changed != expected:
        raise SystemExit(f"structure drift: changed={changed} expected={expected}")

    check_trees = {}
    for obj in check_env.objects:
        if obj.type.name == "Shader" and str(obj.path_id) in TARGETS:
            check_trees[str(obj.path_id)] = obj.read_typetree()
    for pid in TARGETS:
        if tree_hash(check_trees[pid]) != tree_hash(trees[pid]):
            raise SystemExit(f"dump mismatch at {pid}")

    OUT.mkdir(parents=True, exist_ok=True)
    target = OUT / NAME
    target.write_bytes(bundle)
    digest = hashlib.sha256(bundle).hexdigest()
    print(f"bundle {len(bundle)} B  sha256 {digest}")
    print(f"lzma=True objects={len(check_hashes)} changed={len(changed)} dumps=ok")
    (OUT / "report.json").write_text(json.dumps({
        "base": NAME,
        "sourcePackage": PACKAGE.name,
        "node": node_name,
        "size": len(bundle),
        "sha256": digest,
        "objects": len(check_hashes),
        "replaced": replaced,
        "lzma": True,
        "verified": True,
    }, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
