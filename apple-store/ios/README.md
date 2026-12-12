# NEXIUM iOS

SwiftUI client for NEXIUM External. Nine screens, signed license gate, live
player data through our own edge, and a runtime protection stack.

## Layout

```
project.yml                  XcodeGen spec (app + tests)
Nexium/
  App/                       entry point, state, router, dock
  Design/                    tokens, components, plexus field
  Models/                    domain types, remote feed
  Screens/                   activation, home, panel, stats, store,
                             agresivos (parches .TRYSTORE), social,
                             tutoriales, noticias, settings
  Services/                  API client, license, player, feed, patches,
                             prefs, haptics
  Security/                  keychain, anti-debug, jailbreak, integrity,
                             pinning, token verification, decoys
  Resources/                 Info.plist, assets, Pins.json
server/
  license_server.py          reference server (stdlib + cryptography)
  worker/                    Cloudflare Worker (production)
tools/                       icon import (import_logo.py), legacy glyph
                             renderer, obfuscation, sealing, keys, smoke test
secrets/                     private keys (gitignored)
```

## Live edge

| | |
|---|---|
| API | `https://nexium-edge.burgoajustin.workers.dev` |
| Worker | `nexium-edge` (Cloudflare, account `123b886dfd42c0e25bea9cfbe19564d2`) |
| Feed | signed, verified against the pinned key |
| Patches | 7 `.TRYSTORE` packages served at `/api/v2/patch/<id>` |

`NEXIUM_API_BASE` in `project.yml` already points there and `Obfs.apiHost`
carries the same host as a fallback, so a build with no flags talks to the edge.

## Build

```bash
brew install xcodegen
cd apple-store/ios
xcodegen generate
open Nexium.xcodeproj
```

Command line:

```bash
xcodebuild -project Nexium.xcodeproj -scheme Nexium \
  -destination 'generic/platform=iOS' -configuration Release \
  NEXIUM_API_BASE=https://nexium-edge.burgoajustin.workers.dev \
  CODE_SIGNING_ALLOWED=NO build
```

`NEXIUM_API_BASE` may be empty during development; the app falls back to the
host compiled into `Obfs.swift`.

Player stats come through the edge with a 60 s KV cache. The Free Fire
upstream throttles aggressively (30 req/min per IP, shared by Worker egress),
so the worker retries the stats call with exponential backoff; a cold fetch
takes a few seconds, warm reads are instant.

## Protection stack

| Layer | Where | What it stops |
|---|---|---|
| Signed token | `LicenseVerifier` | edited licenses, forged "active" flags |
| Device binding | token `device` claim | copying a key to another phone |
| Keychain, this-device-only | `SecureStore` | backup and migration theft |
| HMAC request envelope | `RequestSigner` | replay, hand-rolled proxying |
| Response HMAC + nonce | `APIClient` | tampered or replayed responses |
| TLS public-key pins | `CertPinning` | MITM with a trusted CA |
| Mach-O `__TEXT` hash | `IntegrityGuard` | patched checks / cracked binary |
| Signed resource manifest | `IntegrityGuard` + `seal_build.py` | swapped bundles, edited feed cache |
| Anti-debug | `AntiDebug` | lldb, Frida, watchpoints, dyld injection |
| Jailbreak signals | `JailbreakDetector` | substrate, ellekit, frida, sandbox escapes |
| Clock guard | `ClockGuard` | rolling the date back to revive a license |
| Decoy routes | `Curtain` | clients built against the obvious API |
| Remote kill switch | feed `minBuild` / `killSwitch` | leaked or broken builds |

Nothing here is a wall. It moves the cost of cracking from "change one boolean"
to "reimplement Ed25519 verification, defeat pinning, patch the text hash and
ship a re-signed IPA" — and the edge still refuses to mint a token for a device
it did not bind.

## Keys

Two Ed25519 pairs, generated once:

```bash
python -c "..."        # see tools/export_worker_secret.py for the format
```

- `secrets/license_ed25519.key` signs license tokens. The public half is pinned
  in `Keys.license`. The private half goes to the worker secret and nowhere
  else.
- `secrets/integrity_ed25519.key` signs the build manifest. Public half pinned
  in `Keys.integrity`.

Regenerating a key invalidates every issued token and every sealed build. Do it
only on a leak, and rotate both sides in the same release.

## Sealing

Run after the binary and resources are final, before codesign:

```bash
python3 -m pip install cryptography      # once, on the build machine
python tools/seal_build.py build/Nexium.app --pin nexium-edge.burgoajustin.workers.dev
```

The Xcode post-build phase does this automatically when `NEXIUM_SEAL=1`:

```bash
xcodebuild ... NEXIUM_SEAL=1 \
  NEXIUM_PIN=nexium-edge.burgoajustin.workers.dev build
```

Skipping `NEXIUM_PIN` writes the manifest but leaves `Pins.json` discretionary,
so pinning stays off; the manifest still protects the resources.

Debug builds ship unsealed on purpose so local development does not fight the
guard. A Release build with no manifest (or a deleted one) is flagged as
tampered, because the seal is required once `DEBUG` is off.

## Content feed

`FeedService` pulls `/api/v2/feed`, verifies the Ed25519 signature over the raw
body, caches to Application Support and applies the sections present. See
`server/worker/README.md` for publishing.

## Tests

```bash
xcodebuild test -project Nexium.xcodeproj -scheme Nexium \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

`LicenseVerifierTests` covers a real token fixture signed by the release key,
tampering, device mismatch, base64url, HKDF/HMAC and rank mapping. `SmokeUITests`
walks the activation gate.

## Server

```bash
python server/license_server.py --port 8789
python tools/smoke_license.py --base http://127.0.0.1:8789
```

The smoke test mirrors the Swift client byte for byte: HKDF derivation, signing
string, envelopes, token verification and the decoys. Run it after any change
to `RequestSigner`, `CryptoBox` or the pepper.

## Known limits

- No Xcode on Windows: this tree compiles on macOS/CI only.
- FairPlay builds encrypt `__TEXT`, so the text hash is skipped when
  `cryptid == 1`; sealing targets direct, ad-hoc and enterprise builds.
- KV is eventually consistent; strict one-device-at-a-time activation needs a
  Durable Object.
- `NexiumAPIBase` in `Info.plist` expands to an empty string unless the build
  setting is set; that is the intended fallback.
