"""Ship the updated HOLO BLUE bundle inside holo-blue.NEXIUM.

Keeps the existing rule (old shaders.eDjuzR... path) untouched so older game
builds keep working, and appends a second rule for the new bundle name
shaders.LJHS8Eq..., both under com.dts.freefiremax.
"""

import hashlib
import io
import json
import os
import plistlib
import sys
import uuid
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
PKG = ROOT / "apple-store" / "patches" / "aim" / "holo-blue.NEXIUM"
BUNDLE = ROOT / "ffmax-holo-blue" / "shaders.LJHS8Eq~2BbINXb70pCKJXKATCqWI~3D"
CATALOG = ROOT / "apple-store" / "patches" / "aim" / "catalog.json"
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"
MAGIC = b"3105PATCH\x00"
NEW_PATH = "Documents/contentcache/Optional/ios/gameassetbundles/" + BUNDLE.name
STAMP = "2026-12-16T00:00:00.000Z"

raw = PKG.read_bytes()
env = plistlib.loads(raw[len(MAGIC):])
schema = int(env["schemaVersion"])
pid = str(env["packageID"])
key = env["publicContentKey"]
aad = f"3105PATCH/v{schema}/payload/{pid.upper()}".encode()
plain = AESGCM(key).decrypt(env["encryptedPayload"][:12], env["encryptedPayload"][12:], aad)
doc = plistlib.loads(plain)
project = doc["project"]
rules = project["rules"]

new_data = BUNDLE.read_bytes()
new_sha = hashlib.sha256(new_data).hexdigest()
print("bundle", len(new_data), "B", new_sha[:16])

existing = {rule["relativePath"] for rule in rules}
if NEW_PATH not in existing:
    rule = {
        "id": str(uuid.uuid4()).upper(),
        "bundleID": "com.dts.freefiremax",
        "relativePath": NEW_PATH,
        "replacementFilename": BUNDLE.name,
        "replacementData": new_data,
    }
    rules.append(rule)
    doc["replacementDigests"][rule["id"]] = hashlib.sha256(new_data).digest()
else:
    rule = next(r for r in rules if r["relativePath"] == NEW_PATH)
    rule["replacementData"] = new_data
    doc["replacementDigests"][rule["id"]] = hashlib.sha256(new_data).digest()

plain = plistlib.dumps(doc, fmt=plistlib.FMT_BINARY, sort_keys=False)
nonce = os.urandom(12)
env = dict(env)
env["encryptedPayload"] = nonce + AESGCM(key).encrypt(nonce, plain, aad)
out = MAGIC + plistlib.dumps(env, fmt=plistlib.FMT_BINARY, sort_keys=False)
PKG.write_bytes(out)

check = plistlib.loads(out[len(MAGIC):])
back = AESGCM(key).decrypt(
    check["encryptedPayload"][:12], check["encryptedPayload"][12:],
    f"3105PATCH/v{schema}/payload/{pid.upper()}".encode(),
)
doc2 = plistlib.loads(back)
assert any(r["relativePath"] == NEW_PATH and r["replacementData"] == new_data for r in doc2["project"]["rules"])
print(f"package {len(out)} B  rules={len(doc2['project']['rules'])}  sha256 {hashlib.sha256(out).hexdigest()}")

catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
for item in catalog["patches"]:
    if item["id"] == "holo-blue":
        item["size"] = len(out)
        item["sha256"] = hashlib.sha256(out).hexdigest()
        item["version"] = STAMP
CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")

source = CONTENT.read_text(encoding="utf-8")
import re
pattern = re.compile(
    r'(id: "holo-blue",.*?size: )\d+(,\s*\n\s*sha256: ")[0-9a-f]{64}(")',
    re.S,
)
source, count = pattern.subn(
    lambda m: f"{m.group(1)}{len(out)}{m.group(2)}{hashlib.sha256(out).hexdigest()}{m.group(3)}",
    source,
)
CONTENT.write_text(source, encoding="utf-8", newline="\n")
print(f"catalog + ContentData pin updated ({count})")
