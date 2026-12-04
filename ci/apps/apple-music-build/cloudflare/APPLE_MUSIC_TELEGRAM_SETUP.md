# Apple Music Telegram key generation

The Apple Music client is registered in the shared Cloudflare D1 project registry as `apple-music` with the key prefix `APPLE`. The deployed Global Control Worker accepts this project during license validation, and the existing Telegram workflow can generate keys for it.

## Telegram flow

An owner opens the owner panel and chooses **Generar key**. The bot lists every active project from D1; the owner selects any project, chooses a duration, and receives a generated key using that project's prefix (for example `APPLE-XXXXXX-XXXXXX-XXXXXX`). The key is stored as an HMAC hash in D1; the plaintext key is only returned to Telegram at generation time. Owners can still choose **Agregar revendedor** to assign a project to a reseller, who can then generate keys from **Mis proyectos**.

## iOS configuration

`ThreeOneOSFive/Info.plist` points the Apple Music client at:

`https://jvztxnx-global-control.burgoajustin.workers.dev/api/v1/keys/validate`

It sends `projectId: apple-music`, so keys generated for other projects are rejected by the API.

## Secrets

Keep `TELEGRAM_BOT_TOKEN`, `TELEGRAM_WEBHOOK_SECRET`, `TELEGRAM_OWNER_ID`, and `LICENSE_SIGNING_SECRET` in Cloudflare Worker secrets only. Do not place them in the iOS app, Git history, or this repository.

## Repeatable database registration

The idempotent migration is in `cloudflare/apple-music-project.sql`. It is safe to run again; it will not create a duplicate project row.
