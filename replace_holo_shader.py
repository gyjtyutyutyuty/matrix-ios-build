"""Swap the HOLO BLUE LJHS payload for the new patch-shader dump.

The attached bundle already carries the project holo shader trees at the two
path IDs; repack it with LZMA and replace only the LJHS rule. The eDjuzR rule
stays untouched.
"""

import hashlib
import json
import os
import plistlib
import re
import struct
import sys
from pathlib import Path

import lzma
import UnityPy
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.path.insert(0, r"C:\Users\hesju\Downloads\Jvztxn")
import unityfs_reader as U

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
PKG = ROOT / "apple-store" / "patches" / "aim" / "holo-blue.NEXIUM"
BASE = Path(r"C:\Users\hesju\Downloads\patch-shader-dumps\shaders.LJHS8Eq~2BbINXb70pCKJXKATCqWI~3D")
CATALOG = ROOT / "apple-store" / "patches" / "aim" / "catalog.json"
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"
MAGIC = b"3105PATCH\x00"
TARGETS = {"-3333330928057165289": "-333", "3504935391519681939": "3504"}
LZMA_PATH = "Documents/contentcache/Optional/ios/gameassetbundles/" + BASE.name
BLOCK = 0x20000
STAMP = "2026-12-17T20:00:00.000Z"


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


raw = BASE.read_bytes()
cab = U.serialized_file(raw)
node = next(k for k in U.extract_nodes(raw) if k.startswith("CAB-"))
base_env = UnityPy.load(cab)
base_objects = {o.path_id: hashlib.sha256(o.get_raw_data()).hexdigest() for o in base_env.objects}
trees = {}
for obj in base_env.objects:
    if obj.type.name == "Shader" and str(obj.path_id) in TARGETS:
        trees[str(obj.path_id)] = obj.read_typetree()
print("dumps", {pid: tree_hash(t)[:12] for pid, t in trees.items()})
print("objects", len(base_objects), "cab", len(cab))

bundle = wrap_lzma(cab, node)
header = U.read_header(bundle)
if header["flags"] & 0x3F != 1:
    raise SystemExit("not LZMA")

check_env = UnityPy.load(U.serialized_file(bundle))
check_objects = {o.path_id: hashlib.sha256(o.get_raw_data()).hexdigest() for o in check_env.objects}
if check_objects != base_objects:
    raise SystemExit("object set drifted in repack")
for obj in check_env.objects:
    if obj.type.name == "Shader" and str(obj.path_id) in TARGETS:
        if tree_hash(obj.read_typetree()) != tree_hash(trees[str(obj.path_id)]):
            raise SystemExit(f"dump mismatch at {obj.path_id}")

print(f"bundle {len(bundle)} B  sha256 {hashlib.sha256(bundle).hexdigest()}")

# Replace the LJHS rule only.
env = plistlib.loads(raw_pkg := PKG.read_bytes()[len(MAGIC):])
pid = str(env["packageID"])
aad = f"3105PATCH/v{int(env['schemaVersion'])}/payload/{pid.upper()}".encode()
doc = plistlib.loads(AESGCM(env["publicContentKey"]).decrypt(
    env["encryptedPayload"][:12], env["encryptedPayload"][12:], aad))
rules = doc["project"]["rules"]
ljs = next(r for r in rules if r["relativePath"] == LZMA_PATH)
ljs["replacementData"] = bundle
doc["replacementDigests"][ljs["id"]] = hashlib.sha256(bundle).digest()

plain = plistlib.dumps(doc, fmt=plistlib.FMT_BINARY, sort_keys=False)
nonce = os.urandom(12)
env = dict(env)
env["encryptedPayload"] = nonce + AESGCM(env["publicContentKey"]).encrypt(nonce, plain, aad)
out = MAGIC + plistlib.dumps(env, fmt=plistlib.FMT_BINARY, sort_keys=False)
PKG.write_bytes(out)
print(f"package {len(out)} B  sha256 {hashlib.sha256(out).hexdigest()}")
print("rules", [r["relativePath"].rsplit("/", 1)[-1] for r in rules])

catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
for item in catalog["patches"]:
    if item["id"] == "holo-blue":
        item["size"] = len(out)
        item["sha256"] = hashlib.sha256(out).hexdigest()
        item["version"] = STAMP
CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")

source = CONTENT.read_text(encoding="utf-8")
pattern = re.compile(r'(id: "holo-blue",.*?size: )\d+(,\s*\n\s*sha256: ")[0-9a-f]{64}(",\s*\n\s*packageID: "[^"]+",.*?version: ")[^"]+(")', re.S)
source, count = pattern.subn(
    lambda m: f"{m.group(1)}{len(out)}{m.group(2)}{hashlib.sha256(out).hexdigest()}{m.group(3)}{STAMP}{m.group(4)}",
    source,
)
if count != 1:
    raise SystemExit(f"pin update matched {count}")
CONTENT.write_text(source, encoding="utf-8", newline="\n")
print("catalog + pin updated")
