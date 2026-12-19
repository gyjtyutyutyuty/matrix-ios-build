# TryStore aim patches

12 `.NEXIUM` packages: four loadout packages, four ANTENA
loadout packages, three legacy packages and HOLO BLUE. They are targeted at
**Free Fire MAX** (`com.dts.freefiremax`) only;
the version field records the publish timestamp, not an app version. Every aim
package writes
`Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D`.

| id | file | group | size | sha256 (first 8) |
| --- | --- | --- | --- | --- |
| head | head.NEXIUM | loadout | 48218 | eca0dff0 |
| neck | neck.NEXIUM | loadout | 48218 | 06fe324c |
| drag | drag.NEXIUM | loadout | 48225 | af757984 |
| pecho | pecho.NEXIUM | loadout | 48226 | 5cc14552 |
| antena-balas | antena-balas.NEXIUM | loadout | 48215 | 3bf2a0b2 |
| antena-cuello | antena-cuello.NEXIUM | loadout | 48216 | 9cee42c9 |
| antena-drag | antena-drag.NEXIUM | loadout | 48214 | 72d8c214 |
| antena-pecho | antena-pecho.NEXIUM | loadout | 48215 | 67441f6b |
| pecho3105 | pecho3105.NEXIUM | legacy | 47655 | d8c3650f |
| cuello3105 | cuello3105.NEXIUM | legacy | 47655 | b3bc573b |
| cuello-drag | cuello-drag.NEXIUM | legacy | 48231 | fe94ba5c |
| holo-blue | holo-blue.NEXIUM | holo | 1638599 | 594e7d16 |

`catalog.json` is the source of truth. The web panel links these files directly;
the iOS app requests them from the worker (`GET /api/v2/patch/<id>`), which
serves the copy stored in the `FEED` KV namespace under `p:<id>`.

All aim packages carry the current 46,720-byte JV5o skeleton and override
`umaBones[8]` (male) and `umaBones[6]` (female). `head` carries the authentic
HEAD `bone_Head` override (`-0.15662`), `neck` and `antena-cuello` the
authentic NECK override (`-0.14370`), and `antena-balas` the BALAS
`bone_Spine` swap. The four `antena-*` packages use the NORMAL/ANTENA JV5o
skeleton/bind poses for each target. `holo-blue` carries only the shader
rules; both shader rules carry MATRIX's own Holo-Blue-Max dump
(`Custom/Nether_Portal_Aura_Fresnel`, `594e7d16`, 1,638,599 bytes).

## Re-import

```
python apple-store/ios/tools/import_trystore_aim.py
```

The script reads `cracked/server_kv/patches/trystore/manifest.json`, copies the
packages, recomputes hashes, and rewrites `catalog.json`. It also refuses any
package whose manifest hash does not match.

## Verification and publishing

```
python apple-store/ios/tools/verify_packages.py
python apple-store/ios/tools/publish_patches.py
```

`verify_packages.py` decodes every in-band envelope, checks AES-GCM, digests,
paths and bundle ids. `publish_patches.py` uploads each package to the `FEED`
namespace as `p:<id>`, updates `apple-store/ios/server/worker/feed.json` from the
catalogue, and posts the feed so the revision increments.

Every client checks `sha256` against the catalogue before use:

- web: the browser downloads the file from `patches/aim/`
- iOS: `PatchService` hashes the bytes returned by the signed request

A mismatch is a hard failure; the package is never handed to the share sheet.
