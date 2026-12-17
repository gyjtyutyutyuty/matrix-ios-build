import json
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path(r"C:\Users\hesju\Downloads\Jvztxn")
CATALOG = ROOT / "apple-store" / "patches" / "aim" / "catalog.json"
README = ROOT / "apple-store" / "patches" / "aim" / "README.md"

items = json.loads(CATALOG.read_text(encoding="utf-8"))["patches"]

lines = [
    "# TryStore aim patches",
    "",
    f"{len(items)} `.NEXIUM` packages: four loadout packages, four ANTENA",
    "loadout packages, three legacy packages and HOLO BLUE. They are targeted at",
    "**Free Fire MAX** (`com.dts.freefiremax`) only;",
    "the version field records the publish timestamp, not an app version. Every aim",
    "package writes",
    "`Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D`.",
    "",
    "| id | file | group | size | sha256 (first 8) |",
    "| --- | --- | --- | --- | --- |",
]
for item in items:
    lines.append(
        f"| {item['id']} | {item['file']} | {item['group']} | {item['size']} | {item['sha256'][:8]} |"
    )
lines += [
    "",
    "`catalog.json` is the source of truth. The web panel links these files directly;",
    "the iOS app requests them from the worker (`GET /api/v2/patch/<id>`), which",
    "serves the copy stored in the `FEED` KV namespace under `p:<id>`.",
    "",
    "All aim packages carry the current 46,720-byte JV5o skeleton and override",
    "`umaBones[8]` (male) and `umaBones[6]` (female). `head` applies the BALAS",
    "`bone_Spine` swap; the other packages retain their own bone overrides. The",
    "four `antena-*` packages use the NORMAL/ANTENA JV5o dump for each target.",
    "`holo-blue` carries only the shader rules.",
    "",
    "## Re-import",
    "",
    "```",
    "python apple-store/ios/tools/import_trystore_aim.py",
    "```",
    "",
    "The script reads `cracked/server_kv/patches/trystore/manifest.json`, copies the",
    "packages, recomputes hashes, and rewrites `catalog.json`. It also refuses any",
    "package whose manifest hash does not match.",
    "",
    "## Verification and publishing",
    "",
    "```",
    "python apple-store/ios/tools/verify_packages.py",
    "python apple-store/ios/tools/publish_patches.py",
    "```",
    "",
    "`verify_packages.py` decodes every in-band envelope, checks AES-GCM, digests,",
    "paths and bundle ids. `publish_patches.py` uploads each package to the `FEED`",
    "namespace as `p:<id>`, updates `apple-store/ios/server/worker/feed.json` from the",
    "catalogue, and posts the feed so the revision increments.",
    "",
    "Every client checks `sha256` against the catalogue before use:",
    "",
    "- web: the browser downloads the file from `patches/aim/`",
    "- iOS: `PatchService` hashes the bytes returned by the signed request",
    "",
    "A mismatch is a hard failure; the package is never handed to the share sheet.",
    "",
]
README.write_text("\n".join(lines), encoding="utf-8", newline="\n")
print("README rewritten with", len(items), "rows")
