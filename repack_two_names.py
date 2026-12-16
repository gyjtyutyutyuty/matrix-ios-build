"""Carry the updated NORMAL assetindexer under the name it ships with.

Every loadout package keeps its existing YJ rule (MAX bundle path) and gains a
second rule that writes the same bytes to the file name the dumps use
(assetindexer.U6Zf...). Same content, both names, so whichever the game reads
gets the updated index.
"""

import hashlib
import json
import os
import plistlib
import re
import sys
import uuid
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
PKGDIR = ROOT / "apple-store" / "patches" / "aim"
DUMP = Path(r"C:\Users\hesju\Downloads\trystore-all-basebone\NORMAL")
CATALOG = PKGDIR / "catalog.json"
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"
MAGIC = b"3105PATCH\x00"
NEW_NAME = "assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"
NEW_PATH = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/" + NEW_NAME
STAMP = "2026-12-16T06:40:00.000Z"

MAP = {
    "head.NEXIUM": "01 - NORMAL BALAS",
    "neck.NEXIUM": "02 - NORMAL CUELLO",
    "drag.NEXIUM": "03 - NORMAL DRAG",
    "pecho.NEXIUM": "04 - NORMAL PECHO",
}


def decode(raw):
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


for package, folder in MAP.items():
    source = DUMP / folder / NEW_NAME
    data = source.read_bytes()
    path = PKGDIR / package
    env, aad, doc = decode(path.read_bytes())
    project = doc["project"]
    rules = project["rules"]

    # Rule that already targets the MAX path keeps the same bytes.
    base = next(r for r in rules if r["bundleID"] == "com.dts.freefiremax")
    base["replacementData"] = data
    doc["replacementDigests"][base["id"]] = hashlib.sha256(data).digest()

    extra = next((r for r in rules if r["relativePath"] == NEW_PATH), None)
    if extra is None:
        extra = {
            "id": str(uuid.uuid4()).upper(),
            "bundleID": "com.dts.freefiremax",
            "relativePath": NEW_PATH,
            "replacementFilename": NEW_NAME,
            "replacementData": data,
        }
        rules.append(extra)
    else:
        extra["replacementData"] = data
    doc["replacementDigests"][extra["id"]] = hashlib.sha256(data).digest()

    out = encode(env, aad, doc)
    path.write_bytes(out)
    print(f"{package:14} {len(data)} B  rules={len(rules)}  pkg {len(out)}  {hashlib.sha256(out).hexdigest()[:16]}")

    _, _, check = decode(out)
    assert any(
        r["relativePath"] == NEW_PATH and r["replacementData"] == data for r in check["project"]["rules"]
    )
    assert check["project"]["rules"][0]["replacementData"] == data

catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
for item in catalog["patches"]:
    if item["id"] in {"head", "neck", "drag", "pecho"}:
        blob = (PKGDIR / item["file"]).read_bytes()
        item["size"] = len(blob)
        item["sha256"] = hashlib.sha256(blob).hexdigest()
        item["version"] = STAMP
CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")

source_text = CONTENT.read_text(encoding="utf-8")
for item in catalog["patches"]:
    if item["id"] not in {"head", "neck", "drag", "pecho"}:
        continue
    pattern = re.compile(
        r'(id: "%s",.*?size: )\d+(,\s*\n\s*sha256: ")[0-9a-f]{64}(")' % re.escape(item["id"]),
        re.S,
    )
    source_text, count = pattern.subn(
        lambda m: f"{m.group(1)}{item['size']}{m.group(2)}{item['sha256']}{m.group(3)}",
        source_text,
    )
    assert count == 1, (item["id"], count)
CONTENT.write_text(source_text, encoding="utf-8", newline="\n")
print("catalog + pins updated")
