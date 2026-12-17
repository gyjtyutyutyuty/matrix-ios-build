"""Insert the ANTENA AimPatch entries into ContentData and renumber orders."""

import json
import re
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
CONTENT = ROOT / "apple-store" / "ios" / "Nexium" / "Models" / "ContentData.swift"
CATALOG = ROOT / "apple-store" / "patches" / "aim" / "catalog.json"

catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
items = catalog["patches"]
source = CONTENT.read_text(encoding="utf-8")


def swift_entry(item):
    return (
        "        AimPatch(\n"
        f'            id: "{item["id"]}",\n'
        f'            name: "{item["name"]}",\n'
        f'            project: "{item["project"]}",\n'
        f'            subtitle: "{item["subtitle"]}",\n'
        f'            detail: "{item["detail"]}",\n'
        f'            group: "{item["group"]}",\n'
        f'            badge: "{item["badge"]}",\n'
        f'            file: "{item["file"]}",\n'
        f'            size: {item["size"]},\n'
        f'            sha256: "{item["sha256"]}",\n'
        f'            packageID: "{item["packageID"]}",\n'
        f'            target: "{item["target"]}",\n'
        f'            bundle: "{item["bundle"]}",\n'
        f'            version: "{item["version"]}",\n'
        f'            order: {item["order"]}\n'
        "        ),"
    )


ANTENA = ["antena-balas", "antena-cuello", "antena-drag", "antena-pecho"]
if 'id: "antena-balas"' not in source:
    anchor = source.index('        AimPatch(\n            id: "pecho3105"')
    block = "\n".join(swift_entry(i) for i in items if i["id"] in ANTENA) + "\n"
    source = source[:anchor] + block + source[anchor:]

# Renumber every order to the catalogue order.
for item in items:
    pattern = re.compile(r'(id: "%s",.*?order: )\d+' % re.escape(item["id"]), re.S)
    source, count = pattern.subn(lambda m: f"{m.group(1)}{item['order']}", source, count=1)
    if count != 1:
        raise SystemExit(f"order update failed for {item['id']}")

# Pin fields stay in sync with the catalogue for every entry.
for item in items:
    pattern = re.compile(
        r'(id: "%s",.*?size: )\d+(,\s*\n\s*sha256: ")[0-9a-f]{64}(",\s*\n\s*packageID: "[^"]+",.*?version: ")[^"]+(")'
        % re.escape(item["id"]),
        re.S,
    )
    source, count = pattern.subn(
        lambda m: f"{m.group(1)}{item['size']}{m.group(2)}{item['sha256']}{m.group(3)}{item['version']}{m.group(4)}",
        source,
        count=1,
    )
    if count != 1:
        raise SystemExit(f"pin update failed for {item['id']}")

CONTENT.write_text(source, encoding="utf-8", newline="\n")
print("ContentData updated:", len(items), "entries")
