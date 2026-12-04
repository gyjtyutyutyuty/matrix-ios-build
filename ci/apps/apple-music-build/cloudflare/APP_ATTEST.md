# App Attest for the Apple Music licence worker

The client (`AppAttestClient.swift`) registers a Secure Enclave key with
`/api/v1/app-attest/challenge` and `/api/v1/app-attest/register`, then signs
every `patch-bundle-key` request. The server verifies the assertion before it
releases the 32-byte patch bundle key.

Attestation is **preferred, never fatal**. When the device cannot attest
(sideload, re-signed build, no entitlement), the client sends the plain
licence-bound request and the worker still answers, unless
`REQUIRE_APP_ATTEST=1`.

## 1. Apply the schema

```bash
cd apple-music-build/cloudflare
npm install
npx wrangler d1 execute jvztxnx-global-control --remote \
  --file migrations/app_attest.sql
```

Creates `license_devices`, `app_attest_keys`, `app_attest_challenges`.

## 2. Set the environment

| Variable | Required | Value |
| --- | --- | --- |
| `APP_ATTEST_APP_ID` | for attestation | `<TEAM_ID>.com.apple.mobile.MobileHouseArrest` |
| `APP_ATTEST_ENVIRONMENT` | for attestation | `production` (distribution) or `development` |
| `APPLE_MUSIC_PATCH_BUNDLE_ENCRYPTION_KEY` | for the bundle key | base64, 32 bytes |
| `REQUIRE_APP_ATTEST` | optional | `1` to reject unsigned attestation |

```bash
npx wrangler secret put APP_ATTEST_APP_ID
npx wrangler secret put APP_ATTEST_ENVIRONMENT
npx wrangler secret put APPLE_MUSIC_PATCH_BUNDLE_ENCRYPTION_KEY
```

`APP_ATTEST_APP_ID` must end with `.com.apple.mobile.MobileHouseArrest`;
otherwise the endpoints answer `503 attestation_unavailable` and the client
falls back to the licence path.

## 3. Verify

```bash
curl -sS https://jvztxnx-global-control.burgoajustin.workers.dev/api/v1/app-attest/challenge \
  -H 'content-type: application/json' \
  -d '{"key":"TRY-XXXXXX-XXXXXX","deviceId":"<uuid>","projectId":"apple-music"}'
```

A `200` returns `challengeId`, `challenge`, `mode`, `expiresAt`. A `401`
means the licence or device binding failed; `503` means the environment is
not configured.

## Contract notes

- `projectId` may be `apple-music` or `trystore`; the key must belong to the
  project it names (`license.slug === projectId`).
- Challenges live 180 seconds, are single use, and are stored as SHA-256.
- The assertion client data is the exact string in
  `AppAttestClient.assertionClientData`:
  `3105 App Attest v1\n<challengeId>\n<challenge>\nPOST\n/api/v1/keys/patch-bundle-key\n<deviceId>`.
- `sign_count` is monotonic; a replayed assertion answers `409`.
- A reinstall rotates the App Attest key; the old row is replaced by the
  `ON CONFLICT(license_key_id, device_id)` upsert.
