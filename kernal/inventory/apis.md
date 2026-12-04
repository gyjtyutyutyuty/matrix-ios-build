# API surface — KERNAL client58 27545.89.18

Source: string scan of the signed IPA (`kernal/tools/scan_urls.py`), raw JSON in
`kernal/inventory/urls.json`. 279 URL literals on 142 hosts total; the runtime
surface below is what the KERNAL stack itself talks to.

## 1. Control plane — `kernal-app-updates.breiner14ramirez.workers.dev`

Origin is per-recipient (`KernalUpdate.plist` → `origin`), so the host changes
per client; the paths do not.

Recovered from `KernalMenu` (`arm64`, chained fixups) by cross-referencing the
`/v1/*` CFStrings to their call sites and reading each request builder and
completion block. Classes: `KUMandatoryUpdate` (policy, ticket),
`KNTTransport` (characters, model, art), `KPClient` (heartbeat), `KRAStore`
(assets), `KSSecurityReporter` (security).

| # | method | path | auth | consumer |
|---|---|---|---|---|
| 1 | POST | `/v1/policy` | Bearer | `KUMandatoryUpdate` |
| 2 | POST | `/v1/ticket` | Bearer | `KUMandatoryUpdate` |
| 3 | POST | `/v1/kernal/heartbeat` | Cookie | `KPClient` |
| 4 | POST | `/v1/characters` | Cookie | `KNTTransport` |
| 5 | GET | `/v1/characters/{requestId}` | Cookie | `KNTTransport` |
| 6 | GET | `/v1/characters/{id}/model.glb` | Cookie | `KNTTransport` |
| 7 | GET | `/v1/art/{slot}/{id}` | Cookie | `KCCharacter` |
| 8 | POST | `/v1/assets/download` | Bearer | `KRAStore` |
| 9 | POST | `/v1/security/report` | Bearer | `KSSecurityReporter` |

Two endpoints (`#8`, `#9`) ignore the per-recipient origin and use a literal
`https://kernal-app-updates.breiner14ramirez.workers.dev/...` URL. The other
seven are built from `KernalUpdate.plist` → `origin`. Bearer value is the same
plist's `credential`; the Cookie is `__Host-avatar_session`, issued by the
Keygen session call (`POST /v1/kernal/session`, section 4) on the same origin.

**Live status (probed 2026-12-03).** The worker routes only part of this
surface now:

| path | response without auth |
|---|---|
| `POST /v1/policy` | 401 `UNAUTHORIZED` |
| `POST /v1/ticket` | 401 `UNAUTHORIZED` |
| `POST /v1/security/report` | 401 `UNAUTHORIZED` |
| `POST /v1/assets/download` | 400 `INVALID_INPUT` |
| `POST /v1/kernal/session` | 404 `NOT_FOUND` |
| `POST /v1/characters` | 404 `NOT_FOUND` |
| `POST /v1/kernal/heartbeat` | 404 `NOT_FOUND` |

The avatar cluster (`#3`–`#7`) plus its session bootstrap are gone from the
worker, so there is no cookie to obtain or inject. The no-key build therefore
loses nothing that still answers; the live surface is policy, ticket, assets
and security, all Bearer-authenticated.

Common transport rules (`KNTTransport request:body:completion:`): scheme must
be `https`, host must equal the origin host, query and userinfo must be empty,
`Accept: application/json` always, `Cookie: <name>=<value>` always, `POST` when
a body exists and `GET` otherwise, `Content-Type: application/json` on POST.
A violation fails the request locally without network traffic.

### 1.1 Policy — `POST /v1/policy`

```
Content-Type: application/json
Authorization: Bearer <credential>

{"client": 5501743, "current_revision": 89, "nonce": "<uuid-v4>"}
```

`client` and `current_revision` come from `KernalUpdate.plist` (`client`,
`revision`); `nonce` is a fresh `NSUUID.UUIDString`. Success is HTTP 200 with a
signed envelope:

```
{"payload": "<b64url>", "signature": "<b64url>",
 "signature_algorithm": "ECDSA_P256_SHA256_DER", "kid": "<signingKeyID>"}
```

Envelope checks (`_KUDecodeEnvelope`): payload 1–12000 b64url chars, signature
10–110, algorithm literal above, `kid` equal to `signingKeyID`, public key
equal to `signingPublicKey` (65-byte uncompressed P-256, first byte `0x04`),
DER signature ≤ 80 bytes. The decoded payload is flat JSON:

```
schema, kind: "policy", client, bundle_id, current_revision, request_nonce,
policy_seq, release_id, min_revision, latest_revision, issued_at, mandatory,
remote_assets
```

`bundle_id` must equal the app's `bundleIdentifier`, `current_revision` must
match the installed revision, and `request_nonce` must equal the UUID that was
sent. Accepted policy is persisted to `KERNAL/UpdatePolicy-v1.dat`;
`remote_assets` triggers the asset store. `mandatory` plus
`min_revision > current` is what raises the blocking update UI. Only 200 with
a valid envelope counts as a result; everything else is discarded.

### 1.2 Ticket — `POST /v1/ticket`

Same transport as policy. Body is the policy body (`client`,
`current_revision`, `nonce`) plus `expected_release`, copied from the current
policy's `release_id`. Success is 200 with an envelope of kind `"ticket"`;
the decoded payload is flat:

```
release_id, latest_revision, manifest_url, expires_at
```

`release_id` must equal the expected release. `manifest_url` must be `https`,
host exactly `kernal-app-updates.breiner14ramirez.workers.dev`, and path
matching `^/m/[A-Za-z0-9_-]{43}$`. It is then wrapped as
`itms-services://?action=download-manifest&url=<manifest_url>` and handed to
the system installer. `ticketNonce` is reused across retries for the same
`release_id` and cleared when the release changes.

### 1.3 Heartbeat — `POST /v1/kernal/heartbeat`

```
Content-Type: application/json
Cookie: <name>=<value>

{"uid": "<64-hex>", "region": "US", "foreground": true,
 "activation": "unknown", "revision": 89}
```

Sent from an ephemeral `NSURLSession` (no cache, no credential storage, no
cookie jar, 15 s request / 20 s resource timeout, redirects followed).
Response 200 is JSON `{"ok": true, "refresh_after": <seconds>}`; only
`ok == true` is accepted and `refresh_after` sets the next refresh deadline
(`last_refresh_start + refresh_after`) rather than a fixed interval. HTTP 401
returns a reset signal: the character session is stopped and
`startForUID:` re-runs the session bootstrap for a fresh cookie. Other
statuses, transport errors and oversized bodies produce no callback. The
timer itself fires every 30 s while foreground; entering background sends one
final heartbeat with `foreground: false` and invalidates the timer.

### 1.4 Character start — `POST /v1/characters`

```
Accept: application/json
Content-Type: application/json
Cookie: <name>=<value>

{"uid": "<64-hex>", "region": "US"}
```

`uid` is the FreeFire player id (`^[0-9a-f]{64}$`); region is fixed to `US`.
Success is HTTP 202 with `{"requestId": "<32 chars>"}` where the id must match
`^[A-Za-z0-9_-]{32}$`. The client stores it and polls immediately.

### 1.5 Character poll — `GET /v1/characters/{requestId}`

```
Accept: application/json
Cookie: <name>=<value>
```

Success is 200 with:

```
{"state": "queued|running|ready|statsPending|failed",
 "statsPending": <bool>,
 "profile": {"uid": "<64-hex>", "items": [...], ...},
 "model": {"url": "/v1/characters/<32>/model.glb",
           "sha256": "<64 lowercase hex>", "pieces": <int >= 1>}}
```

`state` must be one of the accepted set; `profile.uid` must equal the request
uid; `model.url` must match
`^/v1/characters/[A-Za-z0-9_-]{32}/model\.glb$`. `state == "failed"` is
terminal. Transient statuses (transport error, 408, 429, >= 500) retry at most
twice with `2^n` second backoff inside the request deadline; 0 and 499 are
treated as transient too. `statsPending` on a `ready` profile merges the
partial statistics into the cached profile.

### 1.6 Character model — `GET /v1/characters/{id}/model.glb`

Built from the poll's `model.url` relative to the origin, with the avatar
cookie, `cachePolicy = reloadIgnoringLocalCacheData`, 20 s timeout. Requires
HTTP 200, a body length between 28 bytes and 12,000,000 bytes, a SHA-256
equal to `model.sha256`, and a parseable GLB container; then the scene is
installed. Failures mark the model attempt and fall back to the cached
presentation.

### 1.7 Art — `GET /v1/art/{slot}/{id}`

`slot` is the profile piece key, restricted to `AVATAR` or `BANNER`; `id` is
the character id. The path arrives from the server inside the profile pieces
map and is validated client-side: prefix `/v1/art/`, length ≤ 128, same host
as the origin, `https`. Request carries the avatar cookie,
`reloadIgnoringLocalCacheData`, 12 s timeout. Response must be 200, 32 bytes to
1 MB, `Content-Type` in `image/png`, `image/jpeg`, `image/webp` and decode to
an image between 1×1 and 2048×2048 points. Two attempts per slot, cached by
`"<slot>|<id>"`; failures keep the previous image.

### 1.8 Asset download — `POST /v1/assets/download`

```
Content-Type: application/json
Authorization: Bearer <credential>

{"client": 5501743, "sha256": "<64 lowercase hex>"}
```

Literal URL, not origin-relative. Success is 200 with
`application/octet-stream` and a `Content-Length` equal to the descriptor's
`size`; the body is stored under the asset slot. Non-200 or a length mismatch
sets `headersOkay = false`, records `ASSET_STORAGE_UNAVAILABLE` with
`asset_slot`, and the store falls back to the last committed release. One
request in flight at a time, guarded by the store lock.

### 1.9 Security report — `POST /v1/security/report`

```
Content-Type: application/json
Authorization: Bearer <credential>
User-Agent: KERNAL-Security/1.0

{"client": 5501743, "current_revision": 89,
 "reason": "INTEGRITY_FAILURE", "event_id": "<uuid>"}
```

Literal URL, ephemeral session (10 s request / 15 s resource). Success is 200
with `{"ok": true, "received": true, "event_id": "<same uuid>"}`; all three
are required. The report is queued in `KERNAL/SecurityReport-v1.dat` and
retried with backoff; `inFlight` prevents overlap, and `last_attempt` drives
the retry clock. Sent only after an integrity failure, never on the happy
path.


## 2. Diagnostics — `kernal-diagnostics.breiner14ramirez.workers.dev`

| # | method | path |
|---|---|---|
| 10 | POST | `/v1/batches` (JSON, `Authorization: Bearer <credential>`) |

## 3. Recargas — `kernal-recargas.breiner14ramirez.workers.dev`

| # | method | path |
|---|---|---|
| 11 | - | `/v1/session` (cookie `__Host-kr_session`) |

## 4. Keygen license provider — `api.keygen.sh`

Six accounts in this build (the `KERNAL_KEYGEN9` object carries nine; the
shipped dylib only embeds six). Each account gets two endpoints.

| # | method | path |
|---|---|---|
| 12 | POST | `/v1/accounts/5834ce0e-d980-4940-8a60-c0f193d17ddd/licenses/actions/validate-key` |
| 13 | POST | `/v1/accounts/5834ce0e-d980-4940-8a60-c0f193d17ddd/machines` |
| 14 | POST | `/v1/accounts/e33dbd49-6d14-4bdc-be1b-bee82d362507/licenses/actions/validate-key` |
| 15 | POST | `/v1/accounts/e33dbd49-6d14-4bdc-be1b-bee82d362507/machines` |
| 16 | POST | `/v1/accounts/3196800a-c3ad-4fc3-9258-3930ce1deaf5/licenses/actions/validate-key` |
| 17 | POST | `/v1/accounts/3196800a-c3ad-4fc3-9258-3930ce1deaf5/machines` |
| 18 | POST | `/v1/accounts/9446d917-2e90-4e9f-9640-e8cb548d5d9a/licenses/actions/validate-key` |
| 19 | POST | `/v1/accounts/9446d917-2e90-4e9f-9640-e8cb548d5d9a/machines` |
| 20 | POST | `/v1/accounts/58422650-cd01-4d52-b39c-74681e3bd42f/licenses/actions/validate-key` |
| 21 | POST | `/v1/accounts/58422650-cd01-4d52-b39c-74681e3bd42f/machines` |
| 22 | POST | `/v1/accounts/96a78203-ed75-4b1d-aa3e-34b3103e1700/licenses/actions/validate-key` |
| 23 | POST | `/v1/accounts/96a78203-ed75-4b1d-aa3e-34b3103e1700/machines` |

Dead after the no-key patch (`kernal/tools/patch_nokey.py`).

## 5. Legacy reseller backend — `reselleraccsess.com`

Used by `libFFAssets.dylib` (ApiClient) and the reseller login UI in
`TVNativeInt`.

| # | method | path |
|---|---|---|
| 24 | POST | `/api/ipa/auth/login.php` (legacy) |
| 25 | - | `/api/ipa/files/check.php` |
| 26 | - | `/api/ipa/files/download.php` |
| 27 | - | `/api/ipa/logs/record.php` |
| 28 | - | `/soporte.php` |

## 6. FreeFire community API — `developers.freefirecommunity.com`

| # | method | path |
|---|---|---|
| 29 | - | `/api/v1/info?uid=&region=` |
| 30 | - | `/api/v1/stats?uid=&region=` |
| 31 | - | `/api/v1/stats` (KernalCompatLegacy POSTs `{uid, region}`) |
| 32 | - | `/api/v1/bancheck?lang=es&uid=` |
| 33 | - | `/api/v1/image?itemID=` |

Auth is `x-api-key`. Both `libFFAssets` and `KernalCompatLegacy` embed the same
33-byte key XOR `0xa7` (`0x47134` in `__FFLAB __const`, `0xe58180` in
`__const`) and decode it into a stack buffer at run time.

**Live status (2026-12-03).** The stock key expired on 2026-10-01, so the
provider returned `403 AUTH_004` for every call. The no-key build now carries
the live ffhub key via `kernal/tools/patch_player_key.py`:

| path | response with live key |
|---|---|
| `/api/v1/info?uid=11807385&region=BR` | 200 profile |
| `/api/v1/bancheck?lang=es&uid=11807385` | 200 `is_banned:0` |
| `/api/v1/image?itemID=102000001` | 200 PNG |
| `/api/v1/stats` (GET or POST) | 403 `API key request limit reached` |

The stats quota belongs to the key's plan; info, bancheck and image answer
normally. Send a browser-like `User-Agent` on probes: Cloudflare answers
`1010 Access denied` to Python's default agent.

## 7. Target app

Not an HTTP API, but part of the runtime surface: the client writes into
FreeFire's container (`com.dts.freefireth`,
`KernalBileTarget.plist`) through `BileEscape` in `KernalCompat`.

`KernalCompatLegacy` also references `http://127.0.0.1` (local bridge) and
Apple's `gs.apple.com/TSS` (bundled libimobiledevice code, not called by the
cheat).

## Totals

| bucket | hosts | endpoints |
|---|---|---|
| KERNAL control + diagnostics + recargas | 3 | 11 |
| Keygen | 1 | 12 |
| Legacy reseller | 1 | 5 |
| FreeFire community | 1 | 5 |
| **KERNAL runtime total** | **6** | **33** |

Host app (Filza) cloud clients also sit in the same binary, with 39 literals:
Google (15: OAuth + Drive), Dropbox (8), Box (5), Microsoft Graph/OneDrive (6),
SugarSync (1), Tigisoftware license check (4). Those belong to Filza, not to
KERNAL.

The remaining ~207 literals are documentation links (fish shell), license
texts, PNG/XMP metadata and Apple certificate URLs.
