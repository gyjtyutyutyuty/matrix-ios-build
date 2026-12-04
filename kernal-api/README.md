# kernal-api

The backend the client58 IPA now talks to. Replaces the two vendor workers the
build was pinned to (`kernal-app-updates`, `kernal-diagnostics`) and serves the
character/avatar cluster that the vendor shut down.

Live at `https://kernal-api.burgoajustin.workers.dev`.

## Routes

| method | path | consumer | answer |
|---|---|---|---|
| GET | `/` | `KCCharacter` web studio | page with `#uid`, `#region`, `#form`, `kernalStudioReady` |
| GET | `/api/health` | ops | `{ok, origin, client, revision}` |
| POST | `/v1/policy` | `KUMandatoryUpdate` | signed policy envelope, `mandatory: false` |
| POST | `/v1/ticket` | `KUMandatoryUpdate` | signed ticket envelope + manifest URL |
| POST | `/v1/assets/download` | `KRAStore` | KV blob by sha256, 404 when absent |
| POST | `/v1/security/report` | `KSSecurityReporter` | `{ok:true}` |
| POST | `/v1/batches` | `KernalDiagnostics` | `{ok:true}` |
| POST | `/v1/kernal/session` | `KCCharacter` | `__Host-avatar_session` cookie |
| POST | `/v1/kernal/heartbeat` | `KPClient` | `{ok:true, refresh_after:30}` |
| POST | `/v1/characters` | `KNTTransport` | 202 `{requestId}` |
| GET | `/v1/characters/{id}` | `KNTTransport` | `state: ready` + profile + model |
| GET | `/v1/characters/{id}/model.glb` | `KCCharacter` | GLB from KV |
| GET | `/v1/art/{slot}/{id}` | `KCCharacter` | PNG from KV |
| GET | `/m/{43}` | iOS installer | `itms-services` manifest |

The player endpoints (`developers.freefirecommunity.com/api/v1/info|stats|
bancheck|image`) are not proxied: the key patched into `libFFAssets.dylib`
(`ffc_mwwu1r2u_lar6c71ybmkf040kukcb`) answers 200. Recargas is left on the
vendor worker because that page is a live payment flow, not an API this build
implements.

## Signing identity

`gen_keys.py` creates the P-256 key. The client checks the envelope against
`KernalUpdate.plist`:

```
signingPublicKey  87 b64url chars (65-byte uncompressed point)
signingKeyID      64 hex chars (sha256 of the point)
credential        43 b64url chars (Bearer)
origin            https://kernal-api.burgoajustin.workers.dev
```

`keys.json` holds the private JWK and is embedded into `worker.js`. Treat the
file and the deployed script as the same secret.

Envelopes are `{payload, signature, signature_algorithm, kid}` with
`payload = b64url(JSON)` and `signature = b64url(DER ECDSA P-256 SHA-256)`,
DER kept under 80 bytes by trimming integer padding.

## Deploy

Wrangler must be pointed at this directory's config; a parent `wrangler.jsonc`
exists and wins otherwise.

```bat
cd kernal-api
npx.cmd --yes wrangler@latest deploy --config wrangler.toml
```

KV namespace `KERNAL_ASSETS` (`3706e88905a4417db9776ae1ff7c7fd5`) holds:

```
model.glb   ffhub-3d/data/glb/live_11807385.glb
art.png     ffapi-server/ffapi-mp40.png
req:<id>    short-lived character request -> uid (10 min TTL)
```

```bat
npx.cmd --yes wrangler@latest kv key put model.glb --path ..\ffhub-3d\data\glb\live_11807385.glb --namespace-id 3706e88905a4417db9776ae1ff7c7fd5 --remote
npx.cmd --yes wrangler@latest kv key put art.png --path ..\ffapi-server\ffapi-mp40.png --namespace-id 3706e88905a4417db9776ae1ff7c7fd5 --remote
```

The `--remote` flag is mandatory; without it wrangler writes to the local
Miniflare store and the deployed worker returns 404.

## Test

```bat
python kernal-api/test_worker.py
```

Exercises every route, verifies the ECDSA envelope with the plist public key,
checks the model sha256 against the served bytes and confirms the session
cookie flags. Set a browser-like User-Agent on any manual probe: Cloudflare's
bot filter answers 403 to `Python-urllib` before the worker runs.

## Patching the IPA

`kernal/tools/connect_apis.py` rewrites the six C strings in `KernalMenu` and
the four fields in `KernalUpdate.plist` from
`kernal/build/config.client58.json`. Each C string is rewritten whole
(prefix + host + suffix) and NUL-padded in place, so paths like
`/v1/assets/download` survive and no Mach-O offset moves.

```
python kernal/tools/connect_apis.py --ipa <chain output> --out out/_KERNAL_APIS.ipa
python kernal/tools/inject_compat_ui.py --ipa out/_KERNAL_APIS.ipa \
  --dylib kernal/artifacts/libKernalCompatUI.dylib \
  --rcodesign tools/rcodesign/.../rcodesign.exe --out <final>
```
