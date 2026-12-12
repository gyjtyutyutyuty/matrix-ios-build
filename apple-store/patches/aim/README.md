# TryStore aim patches

Seven `.TRYSTORE` packages imported from the TryStore aim catalogue. They are
targeted at **Free Fire MAX** (`com.dts.freefiremax`) only; the version field
records the TryStore publish timestamp, not an app version.

| id | file | group | size | sha256 (first 8) |
| --- | --- | --- | --- | --- |
| head | head.TRYSTORE | loadout | 48213 | bb221c6a |
| neck | neck.TRYSTORE | loadout | 48213 | 34b89318 |
| drag | drag.TRYSTORE | loadout | 48220 | 91c6b919 |
| pecho | pecho.TRYSTORE | loadout | 48221 | d8e26ab5 |
| pecho3105 | pecho3105.TRYSTORE | legacy | 47649 | f3483cbe |
| cuello3105 | cuello3105.TRYSTORE | legacy | 47650 | 3bceab1d |
| cuello-drag | cuello-drag.TRYSTORE | legacy | 48151 | 5b6319e5 |

`catalog.json` is the source of truth. The web panel links these files directly;
the iOS app requests them from the worker (`GET /api/v2/patch/<id>`), which
serves the copy stored in the `FEED` KV namespace under `p:<id>`.

## Re-import

```
python apple-store/ios/tools/import_trystore_aim.py
```

The script reads `cracked/server_kv/patches/trystore/manifest.json`, copies the
packages, recomputes hashes, and rewrites `catalog.json`. It also refuses any
package whose manifest hash does not match.

## Publishing

```
python apple-store/ios/tools/render_web_patches.py
python apple-store/ios/tools/publish_patches.py
```

`render_web_patches.py` rewrites the Agresivos grid in `apple-store/index.html`
from the catalogue (run it with `--check` to detect drift). `publish_patches.py`
uploads each package to the `FEED` namespace as `p:<id>`, updates
`apple-store/ios/server/worker/feed.json` with the catalogue, and posts the feed
so the revision increments.

## Verification

Every client checks `sha256` against the catalogue before use:

- web: the browser downloads the file from `patches/aim/`
- iOS: `PatchService` hashes the bytes returned by the signed request

A mismatch is a hard failure; the package is never handed to the share sheet.
