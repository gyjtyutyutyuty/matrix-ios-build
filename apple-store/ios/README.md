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
                             patch activation, prefs, haptics
  Sandbox/                   runtime probe, sandbox bridge, loader hand-off,
                             kernel vector catalog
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

## Patch pipeline

`AgresivosView` no longer stops at the share sheet. A tap on **Activar** runs:

1. `PatchService` downloads `/api/v2/patch/<id>` with the HMAC envelope and
   rejects any body whose SHA-256 differs from the feed.
2. `PatchPackage.inspect` checks the `3105PATCH\0` magic, the binary plist,
   `schemaVersion >= 1` (the core packages are schema 2, the two 3105 variants
   are schema 1) and a non-empty `encryptedPayload`.
3. `RuntimeEnvironment.probe` measures the actual host: OS version, jailbreak
   artefacts, `/var/jb`, loader schemes and a real write outside the container.
   It also records the sandbox route for this OS: `hotd0g` on iOS 15.0 – 27.3,
   `none` outside that range.
4. `PatchActivationStore` delivers the verified file:
   - jailbreak or loader already granting write access → copy into
     `Documents/Inbox` and open `trystore://import?path=…`;
   - stock iOS 15 – 27.3 → `Hotd0gDelivery` grants the container through
     VoiceShortcuts and writes the package into the first reachable inbox
     (TryStore `Documents/Inbox`, then `/var/mobile/Documents/TryStore`, then
     Free Fire MAX `Documents/TryStore`), re-reads it and compares SHA-256;
   - every write refused → present the share sheet with the verified file.

Every step is persisted per `id#sha256` slot, so a rotated package re-verifies
instead of inheriting the old state. The UI shows `VERIFICADO`, `INSTALADO`,
`ENTREGADO`, `ACTIVO` or the exact failure.

`ACTIVO` is earned, never assumed. The payload is sealed for the loader —
`wrappedContentKey` is a 60-byte box and the private key is not in the app — so
**Comprobar** runs `ActivationAudit`: a bounded scan (300 entries, 256 KB per
file, depth 3) of the TryStore container for a file that names the package
UUID. Only a hit upgrades the pill to `ACTIVO`. A missing record leaves it at `ENTREGADO` with the reason, and a package still sitting in the inbox reports
that the loader has not taken it yet.

### TryStore transaction boundary

Nexium records a handoff receipt after a verified package is written and sent to
TryStore. The receipt binds the package UUID and SHA-256 to the delivered path;
it is not treated as proof that the loader applied the package. The **Restaurar**
control is enabled only when TryStore publishes a documented restore URL
template in `Info.plist` under `TryStoreRestoreURLTemplate`, containing both
`{packageID}` and `{transactionID}`. Nexium then opens that route and reports
that restoration was requested. Only TryStore may confirm `APPLIED` or
`RESTORED`, because it owns decryption, target-path resolution, backups,
journaling, rollback, and the original-file restore operation.

Without that key, Nexium fails closed and does not delete inbox files or claim
that a package was restored.

`SettingsView` exposes the same probe as the **Entorno** card, plus a **Probar
escape** button that connects to VoiceShortcuts and asks for a write token on
`/private/var/mobile/Containers`, and the vector catalog: sandbox extension,
loader hand-off, hotd0g, external dylib (`Documents/Vectors`, must export
`nexium_vector_ready`) and the iOS 27 kernel row. No public iOS 27 kernel
primitive ships in this build; the row states that plainly instead of inventing
an exploit. The sandbox route is a public userspace escape, not a kernel bug.

### Sandbox escape (hotd0g)

`Nexium/Sandbox/hotd0g/` vendors the public hotd0g shim (Simon Münch,
GPL-3.0). It resolves a bookmark through `com.apple.siri.VoiceShortcuts.xpc`
without the access check its sibling methods have, then consumes the returned
sandbox extension. `Hotd0gEscape` runs the route ladder — plain bookmark,
LocalStorage `fid=`, PhotosFileProvider traversal — and stops at the first one
that yields write access. `AppContainerLocator` then walks
`Containers/Data/Application` and matches Free Fire MAX by
`MCMMetadataIdentifier`, never by directory order.

Requirements and limits:

| Item | Detail |
|---|---|
| OS range | iOS 15.0 – 27.3 (upstream tested through 27.3 RC) |
| Entitlements | none required; the Siri capability changes nothing |
| Carrier | needed on iOS 18/27 for the Photos route; iCloud Drive supplies it, otherwise the plain/fid routes are tried first |
| Reach | `/private/var/mobile/{Containers,Media,Library,Documents}` only |
| Not reachable | app bundles, system groups, `/private/var/db`, root-owned files |
| Persistence | one process, one launch; nothing is installed system-wide |

The shim is GPL-3.0. Keep its header and `LICENSE` intact when redistributing,
and treat the app that links it as GPL-3.0 for that build.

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

Jailbreak, loader and sandbox signals raise the verdict to **suspicious** but are
capped below the blocking threshold. A loader is the delivery environment for
patches, so treating its presence as hostile would lock out the devices the
pipeline exists for. Binary drift, decrypted text, clock rollback and debugger
signals still drive the score into **hostile** and refuse activation.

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
tampering, device mismatch, base64url, HKDF/HMAC and rank mapping.
`PatchActivationTests` covers package magic, schema rejection, truncation, the
activation state round-trip and hash-bound slots. `SmokeUITests` walks the
activation gate.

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
- No public iOS 27 kernel vector exists at this build date, so the app does not
  ship one. Delivery uses the hotd0g sandbox escape (iOS 15 – 27.3), a loader
  hand-off or the share sheet; the Entorno card reports which path the device
  actually supports.
- `NexiumAPIBase` in `Info.plist` expands to an empty string unless the build
  setting is set; that is the intended fallback.
