# NEXIUM edge (Cloudflare Worker)

License issuance, player proxy and the remote content feed, all on Cloudflare's
edge. No VPS, no always-on Python process.

```
GET  /healthz
POST /api/v2/license     activate | verify | renew | release
GET  /api/v2/player      uid, region            (HMAC-signed)
GET  /api/v2/banner      uid, region            (302 to upstream PNG)
GET  /api/v2/feed        signed content feed
POST /api/v2/feed        admin: replace the feed
POST /api/v2/attest      telemetry
GET  /api/v1/*           curtain (decoys)
```

## Deployed instance

| | |
|---|---|
| Worker | `nexium-edge` |
| Account | `Burgoajustin@gmail.com` (`123b886dfd42c0e25bea9cfbe19564d2`) |
| URL | `https://nexium-edge.burgoajustin.workers.dev` |
| LICENSES / DEVICES / FEED | `295d465a64d34b7588b0cdf5a92c4815` / `c0e0d015f4264e6b9112052131cd1191` / `f04dea616d344a3382f2a4b3e263deb5` |

Every command below passes `--config wrangler.toml --name nexium-edge`. The repo
root has a `wrangler.jsonc` for the unrelated `vztxn` worker; without `--config`
wrangler walks up, picks that file and edits the wrong worker.

## 1. One-time setup

```bash
npm install -g --allow-scripts=esbuild,workerd wrangler
wrangler login

wrangler kv namespace create LICENSES --config wrangler.toml
wrangler kv namespace create DEVICES  --config wrangler.toml
wrangler kv namespace create FEED     --config wrangler.toml
```

Paste the three ids into `wrangler.toml`, then load the secrets:

```bash
python ../../tools/export_worker_secret.py          # writes secrets/license_pkcs8.b64

type ..\..\secrets\license_pkcs8.b64 | wrangler secret put LICENSE_PRIVATE_KEY --config wrangler.toml --name nexium-edge
type ..\..\secrets\feed_admin.token  | wrangler secret put FEED_ADMIN_TOKEN   --config wrangler.toml --name nexium-edge
type upstream.key                       | wrangler secret put UPSTREAM_KEY       --config wrangler.toml --name nexium-edge
```

`LICENSE_PRIVATE_KEY` is the private half of the key pinned in the app
(`Keys.license` in `Nexium/Security/IntegrityGuard.swift`). Never commit it.

Deploy:

```bash
wrangler deploy --config wrangler.toml
```

The app already defaults to the deployed host (`Obfs.swift` and
`NEXIUM_API_BASE` in `project.yml`). No build flag needed.

A custom domain is still worth it before pinning, because `*.workers.dev`
certificates rotate and would break a pin:

```bash
wrangler domain add api.nexium.example --config wrangler.toml
python tools/seal_build.py build/Nexium.app --pin api.nexium.example
```

## 2. Pin the certificate

After the domain resolves, seal the app and write the pin set:

```bash
python tools/seal_build.py build/Nexium.app --pin api.nexium.example
```

`Pins.json` gets the leaf public-key digest plus the chain digests, so a
renewal that keeps the key keeps working. Re-seal on every cert change.

## 3. Update content remotely

The feed is signed at read time, so publishing is a single request. The app
verifies the signature against the pinned key, caches by revision, and applies
the sections it knows about.

```bash
TOKEN=$(cat ../../secrets/feed_admin.token)
curl -X POST https://nexium-edge.burgoajustin.workers.dev/api/v2/feed \
  -H "X-Nexium-Admin: $TOKEN" \
  -H "Content-Type: application/json" \
  --data @feed.json
```

The feed is already live (`revision 2`, 4 news, 12 store items). Revision is
server-owned and increments on every POST, so rollback means reposting the old
content, not setting `revision` by hand.

`revision` is incremented by the worker when omitted. Publish only the sections
you changed; empty arrays are ignored and the shipped copy stays.

Anything you can express in the feed goes live without an App Store review:

| Field | Effect |
|---|---|
| `news`, `store`, `tutorials`, `socials` | replace the shipped catalogue |
| `notice` | banner at the top of Home (`kind`: `info` or `warning`, `until`: epoch) |
| `minBuild` | forces an update on older builds |
| `killSwitch` | closes the app until `killSwitch: false` |

Force an update for everyone:

```bash
curl -X POST https://nexium-edge.burgoajustin.workers.dev/api/v2/feed \
  -H "X-Nexium-Admin: $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"minBuild":"2.1.0","killSwitch":false}'
```

Roll back a bad push by posting the previous feed with a higher revision.

## 4. License administration

Keys live in the `LICENSES` namespace as `k:<KEY>`; the device index is
`d:<fingerprint>`.

```bash
# inspect (--remote is required; without it wrangler reads a local empty store)
wrangler kv key get --remote --config wrangler.toml \
  --namespace-id 295d465a64d34b7588b0cdf5a92c4815 "k:NEXM-DEMO-2026-0001"

# free a key from a device (clear device + device index)
wrangler kv key put --namespace-id <LICENSES_ID> "k:NEXM-..." \
  '{"plan":"EXTERNAL","device":null,"issued":1765000000,"expires":1796536000,"revoked":false}'
wrangler kv key delete --namespace-id <DEVICES_ID> "d:<fingerprint>"

# revoke
wrangler kv key put --namespace-id <LICENSES_ID> "k:NEXM-..." \
  '{"plan":"EXTERNAL","device":null,"issued":1765000000,"expires":1796536000,"revoked":true}'
```

`NEXM-DEMO-2026-0001` is seeded automatically on first read.

### API minting

```bash
ADMIN=$(cat ../../secrets/feed_admin.token)

# mint one 30-day EXTERNAL key
curl -X POST https://nexium-edge.burgoajustin.workers.dev/api/v2/admin/key \
  -H "X-Nexium-Admin: $ADMIN" -H "Content-Type: application/json" \
  -d '{"days":30,"plan":"EXTERNAL","count":1}'

# revoke / unbind
curl -X POST https://nexium-edge.burgoajustin.workers.dev/api/v2/admin/revoke \
  -H "X-Nexium-Admin: $ADMIN" -d '{"key":"NEXM-XXXX-XXXX-XXXX"}'
curl -X POST https://nexium-edge.burgoajustin.workers.dev/api/v2/admin/unbind \
  -H "X-Nexium-Admin: $ADMIN" -d '{"key":"NEXM-XXXX-XXXX-XXXX"}'
```

`count` is clamped to 50, `days` to 3650, and the plan must exist in `PLANS`.
Each key is stored as `k:<KEY>` with `device`/`udid` null until activation.

### Telegram bot

```bash
wrangler secret put TELEGRAM_BOT_TOKEN --config wrangler.toml --name nexium-edge
wrangler secret put TELEGRAM_ADMIN_IDS --config wrangler.toml --name nexium-edge
wrangler secret put TELEGRAM_WEBHOOK_SECRET --config wrangler.toml --name nexium-edge

curl "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/setWebhook" \
  -d "url=https://nexium-edge.burgoajustin.workers.dev/api/v2/telegram" \
  -d "secret_token=$TELEGRAM_WEBHOOK_SECRET"
```

Commands: `/key [días] [plan] [cantidad]`, `/info KEY`, `/revoke KEY`,
`/unbind KEY`, `/stats`, `/id`. Unlisted ids get "No autorizado." and nothing
else. The webhook refuses any request without the secret header, so the path can
stay public.

## 4b. Client user agent

Cloudflare's browser check answers `403 error code: 1010` to clients that look
like scripts. A bare `python-urllib` request is refused; `URLSession` clients
(`Nexium/2.0.0 CFNetwork/... Darwin/...`) and any Safari UA pass. Keep
`User-Agent` set in `APIClient` and in `tools/smoke_license.py`; if you add a
custom domain, turn Browser Integrity Check off for the API host instead of
relying on the UA.

## 4c. Upstream throttling

The Free Fire API limits around 30 requests/minute per IP and treats Cloudflare
Worker egress addresses as shared. `/api/v2/player` retries the profile and
stats calls with exponential backoff and caches the assembled payload in the
`FEED` namespace for 60 s. A cold call can take 3-5 s; do not remove the retry
wrapper or career stats come back zeroed.

## 5. Edge hardening

Add these in the Cloudflare dashboard (Security → WAF):

1. **Rate limit** `/api/v2/license` at 20 requests per minute per IP.
2. **Rate limit** `/api/v1/*` at 60 per minute per IP; decoys should look cheap
   but not be a free amplifier.
3. **Managed rules** on, plus Bot Fight Mode.
4. **Transform rule**: strip `X-Nexium-*` headers on requests from outside the
   expected build (optional, breaks testing if wrong).

KV is eventually consistent. Two simultaneous activations of the same key on
two devices can both pass the check; the second write wins and one device ends
up with a token that the server will reject on the next `verify`. If that
matters, move the license record to a Durable Object keyed by license key.

## 6. Decoys

`/api/v1/status`, `/api/v1/license`, `/api/v1/player` answer with plausible
JSON. The license decoy returns a token signed by a throwaway key generated per
isolate, so it never validates against the app's pinned key. Traffic to them is
visible in analytics; treat any volume as someone probing a dumped build.

## 7. Local Python server

`../license_server.py` implements the same protocol for offline work:

```bash
python ../license_server.py --port 8789
python ../../tools/smoke_license.py --base http://127.0.0.1:8789
```

It has no feed endpoint; use the worker for that.
