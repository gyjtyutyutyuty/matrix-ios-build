"""Loadout rules must target the updated JV5o assetindexer file.

Path and filename are assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D for all
four packages. Content is that file from the NORMAL dump; BALAS ships only the
U6Zf blob, so its bytes go under the new name.
"""

import hashlib
import json
import os
import plistlib
import re
import sys
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
PKGDIR = ROOT / "apple-store" / "patches" / "aim"
DUMP = Path(r"C:\Users\hesju\Downloads\trystore-all-basebone\NORMAL")
CATALOG = PKGDIR / "catalog.json"
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"
MAGIC = b"3105PATCH\x00"
NEW_NAME = "assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D"
FALLBACK = "assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"
NEW_PATH = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/" + NEW_NAME
STAMP = "2026-12-16T07:20:00.000Z"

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
    origin = NEW_NAME
    if not source.exists():
        source = DUMP / folder / FALLBACK
        origin = FALLBACK
    data = source.read_bytes()

    path = PKGDIR / package
    env, aad, doc = decode(path.read_bytes())
    project = doc["project"]
    rule = project["rules"][0]

    rule["bundleID"] = "com.dts.freefiremax"
    rule["relativePath"] = NEW_PATH
    rule["replacementFilename"] = NEW_NAME
    rule["replacementData"] = data
    project["rules"] = [rule]
    doc["replacementDigests"] = {rule["id"]: hashlib.sha256(data).digest()}
    project["bundleIdentifiers"] = sorted(
        set(project.get("bundleIdentifiers") or []) | {"com.dts.freefiremax"}
    )

    out = encode(env, aad, doc)
    path.write_bytes(out)
    print(f"{package:14} {origin[:28]:28} {len(data)} B  pkg {len(out)}  {hashlib.sha256(out).hexdigest()[:16]}")

    _, _, check = decode(out)
    rules = check["project"]["rules"]
    assert len(rules) == 1 and rules[0]["relativePath"] == NEW_PATH
    assert rules[0]["replacementData"] == data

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
