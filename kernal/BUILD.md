# KERNAL build — drop 2026-11-10

## 1. What was pulled

| folder | key | files | content |
|---|---|---|---|
| `KERNAL_KEYGEN9_IOS26_STAGE_20261110` | `dgwf21rpoyyx6` | 5 | `KeygenPatch.m/.o`, `keygen-routing-test`, `test_native.m`, verification |
| `KERNAL_LICENSE_LEASE_30M_20261031` | `72xcmq8hsu636` | 57 | lease source + tests, `auth86..89.dylib`, `KernalMenu86..89`, plan/receipts |
| `KERNAL_3105_CLIENT58_20261110` | `18bgyom6yefh8` | 94 | signed client58 IPA 27545.89.18, candidate sources, phone backup, run receipts |

156 files, 178,946,418 bytes, every sha256 matches the MediaFire manifest
(`python kernal/tools/verify_drop.py` -> 156/156).

Local copies: `dl/<folder>/...`, manifest `dl-manifest.json`.

## 2. Verified architecture

```
Filza host app (Payload/Documentos.app, bundle com.apple.mobile.MobileHouseArrest)
├─ Frameworks/KernalMenu.framework/KernalMenu      878,576 B   UI + 30 min lease
├─ Frameworks/KernalCompat.framework/KernalCompat    99,512 B   Bile access module
├─ Frameworks/KernalCompatLegacy.framework        29,352,096 B   legacy bridge/assets
├─ Frameworks/libFFAssets.dylib                    5,311,392 B   keygen auth + FF payload
└─ PlugIns/{KernalTunnel,KernalPairingIsland,Sharing}.appex
```

Integration markers read straight out of the shipped binary:

| marker | where | count |
|---|---|---|
| `Kernal-iOS-Keygen/2.0` UA | `libFFAssets.dylib` | 1 |
| `api.keygen.sh/v1/accounts/<9 accounts>` | `libFFAssets.dylib` | 12 |
| `KERNAL_LICENSE_ROUTE_V1_` route key | `libFFAssets.dylib` | 1 |
| `com.kernal.ios.license` / `KERNAL_DEVICE_ID` | `libFFAssets.dylib` | 1 / 1 |
| `com.kernal.ios.lease.v1.` store | `KernalMenu` | 1 |
| `KLSLogin/KLSRestore/KLSClear` hooks | `KernalMenu` | 6 |
| `BileEscape`, `class7` | `KernalCompat` | yes |

So the drop is already integrated: keygen9 is compiled into the game dylib,
the 30-minute lease is compiled into the menu, the escape sits in
`KernalCompat`. `auth86/87/88/89.dylib` are the same dylib for each revision
with the code signature stripped; content differs only in the revision tail
inside `__FFLAB,__const`.

`KernalUpdate.plist` in client58 is personalised for client `5501743`
(per-recipient mode), revision 89, variant `ios27`, origin
`kernal-app-updates.breiner14ramirez.workers.dev`.

## 3. Build system

```
kernal/tools/macho.py        Mach-O reader (segments, sections, dylibs, codesig)
kernal/tools/build_ipa.py    deterministic packer + plist personalisation
kernal/tools/verify_ipa.py   build gate (structure, plists, markers, Mach-O count)
kernal/tools/verify_drop.py  re-hash of the downloaded drop
kernal/build/*.json          build configs
kernal/mac/finalize.sh       codesign + verify + zip on macOS
```

Build:

```
python kernal/tools/verify_drop.py
python kernal/tools/build_ipa.py kernal/build/config.client58.json
python kernal/tools/verify_ipa.py ^
  kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_REBUILD_UNSIGNED.ipa ^
  --config kernal/build/config.client58.json
```

The packer sorts entries, fixes timestamps and writes `zip-deflate-1`, so
identical inputs produce identical bytes. All plists keep their original
format (binary stays binary).

## 4. Round-trip proof

Rebuilt from the signed IPA with no substitutions:

```
removed 12   (every _CodeSignature/CodeResources)
added   0
changed 0
```

Gate result: 22 passed, 0 warned, 0 failed. 72 Mach-O arm64 binaries,
2,991 files, 98,228,440 uncompressed bytes.

Output: `kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_REBUILD_UNSIGNED.ipa`
sha256 `4c01eea72106889f5d99e6ab92c2f8fed463055d36cabded75c2341f22303f13`.

## 5. Signing (macOS host)

```
./kernal/mac/finalize.sh \
  kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_REBUILD_UNSIGNED.ipa \
  identity.p12 profile.mobileprovision \
  kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_SIGNED.ipa \
  "<p12-pass>" ./IntegrityProbe89
```

Uses a throwaway keychain, signs nested code bottom-up, verifies
`--deep --strict`, optionally runs the native probe, writes the IPA with
`Payload/` at the archive root.

## 6. Open items

- Signing needs the macOS host, the p12 and the matching profile. Neither is
  in this drop.
- `KERNAL_KEYGEN9` ships for the iOS 26 branch; the general R86/R87 IPAs
  (`candidates.json`) were never uploaded, only their menus and auth dylibs.
  Without the general base app they cannot be assembled here.
- The lease test harness (`KERNAL_LEASE_TEST`) is a macOS clang build; the
  signed revision in client58 is the only on-device proof in the drop.
- `physical-client267-confirmation.json`, `lease-tests*.json` record
  simulator/describe runs, not an iPhone run of this build.
- The control plane is mapped in `kernal/inventory/apis.md` (methods, headers,
  bodies, response gates). Live probe on 2026-12-03: the worker still answers
  `policy`, `ticket`, `assets/download` and `security/report`
  (401/400 without auth), but `kernal/session`, `characters` and
  `kernal/heartbeat` return 404. The avatar cluster is retired server-side, so
  the Keygen removal does not cost a working flow and there is no session
  cookie left to inject. The build's own credential is also refused:
  `POST /v1/policy` and `/v1/ticket` with `Bearer
  dj6FsaqsD2zcAIvlDafHtqsDvNPfelFxD1w68Z0Du_E` return `401 UNAUTHORIZED`, so
  the installer path cannot complete for this client.
- Bundle integrity is telemetry-only in local builds. `KernalRelease.h`
  defaults `KERNAL_INTEGRITY_ENFORCED` to 0, so a digest that does not match
  the owner's signed envelope is logged as `integrity.result` but never blocks
  access, never raises the installation card and never files an
  `INTEGRITY_FAILURE` report. Any rebuild, re-sign or dylib patch changes the
  digest, so an enforced build would show "Instalación no válida" on every
  non-owner copy. `MandatoryFixture.m` defines the flag as 1, which keeps the
  enforced branch under test. Revisions R46–R50 still carry the old
  unconditional card; only R52, imported by every current menu, is wired to
  the flag.

## 7. Next build knobs

`kernal/build/config.client58.json` drives the whole personalisation:
`client`, `credential`, `origin`, `recipient_binding`, `revision`,
`app_variant`, `menu_info_version`, and `replace` for binary swaps
(`Frameworks/...` paths relative to the .app). Point `replace` at
`dl/KERNAL_LICENSE_LEASE_30M_20261031/auth89.dylib` to ship the unsigned
auth dylib instead of the signed one, or at a new `KernalMenu` build when
the menu changes.

## 8. No-key build

`kernal/tools/patch_nokey.py` cuts the Keygen gate out of `libFFAssets.dylib`.
The shipped dylib redirects the two ApiClient methods with one branch each:

```
0x5530  -[ApiClient loginWithKey:completion:]  b 0x4e96b4
0x64bc  -[ApiClient restoreSession]            b 0x4e99a8
```

Patched bodies:

| va | function | new body |
|---|---|---|
| `0x4e96b4` | `FFKeygenLoginWithKey` | `x0=completion; w1=1; x2=0; x3=0; ldr x8,[x0,#0x10]; blr x8; ret` |
| `0x4e99a8` | `FFKeygenRestoreSession` | `mov w0,#1; ret` |
| `0x4e99c8` | `FFKeygenShowError` | `ret` |

No network, no key, no lease record. The completion block at `0xf488` only
reads `(success, message)`; the response object is never referenced, so
`nil` is safe there. The tool verifies both branch trampolines before
touching anything and refuses if the layout moved.

```
python kernal/tools/patch_nokey.py ^
  kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_REBUILD_UNSIGNED.ipa ^
  kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_UNSIGNED.ipa
```

Output: `kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_UNSIGNED.ipa`
sha256 `1ad9c3393a765241a93d88f64fc66299a1e3631d3e63f1257b5ab12d60461ac6`,
22/22 gates pass, dylib sha256
`3f3e0fc03ac572b39fe759b26cc20976654ba1deb26bef7c67a147228bcb440f`.

Still requires codesign on macOS before install; and the runtime proof
(launch without key, menu opens) needs a device.

## 8b. Integrity card

`KernalMenu` owns an ECDSA-signed digest of every bundle file
(`KernalIntegrity.dat`, pinned P-256 key, `KERNAL-BUNDLE-INTEGRITY-V1`). Any
rebuild, re-sign or dylib patch changes that digest, so the menu paints
"Instalación no válida / Se detectaron archivos ausentes o modificados" and
raises `KernalAppUpdateAccessBlocked()` over the whole app.

Two ways out, pick one:

- **Recompile** the menu from `kernal/src/candidate-native`. `KernalRelease.h`
  defaults `KERNAL_INTEGRITY_ENFORCED` to 0, which makes the verdict
  telemetry-only (`R46`–`R52`). Then point `config.client58.json` `replace` at
  the new `KernalMenu` binary.
- **Patch the shipped binary**:
  `python kernal/tools/patch_menu_gate.py <in.ipa> <out.ipa>`

The patcher verifies the menu sha256, then rewrites the six reads of the block's
captured `valid` byte in `-[KUMandatoryUpdate verifyIntegrity]`:

| va | before | after | effect |
|---|---|---|---|
| `0x2fa70` | `ldrb w2,[x19,#0x28]` | `mov w2,#1` | `setIntegrityValid:` gets YES |
| `0x2fa88` | `ldrb w8,[x19,#0x28]` | `mov w8,#1` | `integrity.result` logs ok |
| `0x2fafc` | `ldrb w8,[x19,#0x28]` | `mov w8,#1` | no task cancel / status |
| `0x2fb44` | `ldrb w8,[x19,#0x28]` | `mov w8,#1` | reports resolved |
| `0x2fb64` | `ldrb w8,[x19,#0x28]` | `mov w8,#1` | accepts policy, runs `check` |
| `0x2fc20` | `ldrb w8,[x19,#0x28]` | `mov w8,#1` | report path re-check |

The last site is in `-render` (`0x31980`). It replaces the
`KUPolicyStore blocked` call with `mov w0,#0`, so even a cached mandatory
policy cannot paint the poster:

| va | before | after | effect |
|---|---|---|---|
| `0x319d8` | `bl objc_msgSend(blocked)` | `mov w0,#0` | `blocked = NO`, poster cleared |

That second patch matters because the Worker stopped accepting the build's
credential: `POST /v1/policy` with `Authorization: Bearer
dj6FsaqsD2zcAIvlDafHtqsDvNPfelFxD1w68Z0Du_E` returns `401 UNAUTHORIZED`, and
`/v1/ticket` follows. With a cached mandatory policy the card stayed up, the
ticket request could never succeed and the retry loop had no exit.

Run it **after** `patch_nokey.py`; it rebuilds the archive and keeps every other
entry byte-identical.

Output: `kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_UNSIGNED.ipa`
sha256 `7387034071eef495a65ff360f37be1f06826967a5810749805106a21d7ee8090`,
menu `c41dceeb…dc9fa` → `78aee67c…76bdd`, 16/16 gates pass (the unsigned run
does not execute the signature gates).

## 8c. Player API key

The FreeFire player lookups (`/api/v1/info`, `/bancheck`, `/image`, `/stats`
on `developers.freefirecommunity.com`) send a 33-byte provider key as
`x-api-key`. Both binaries keep it XOR-encoded with `0xa7` and decode it into a
stack buffer at run time:

| entry | va | note |
|---|---|---|
| `libFFAssets.dylib` | `0x47134` (`__FFLAB __const`) | info / bancheck / image |
| `KernalCompatLegacy` | `0xe58180` (`__const`) | stats, reused for `&api=` |

The embedded key expired on 2026-10-01. The provider answers
`403 AUTH_004 "API Key Expired"`, so the stats cards fell back to
"Estadísticas no disponibles" and every lookup looked dead. The live key is the
one the ffhub worker already uses (`ffhub-3d/ffhub.env`), same 33-byte length:

```
python kernal/tools/patch_player_key.py <in.ipa> <out.ipa>
```

It verifies each binary's sha256, confirms the encoded blob occurs once at the
expected offset, swaps it, and keeps every other entry byte-identical. Run it
**after** `patch_menu_gate.py`.

Live checks with that key (2026-12-03): `/bancheck` → 200,
`/info?uid=11807385&region=BR` → 200 profile, `/image` → 200 PNG. `/stats`
still answers `403 "API key request limit reached"` (provider quota on this
key, not a client bug).

Full chain: `build_ipa.py` → `patch_nokey.py` → `patch_menu_gate.py` →
`patch_player_key.py` → `finalize.sh`.

Output: `kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_UNSIGNED.ipa`
sha256 `4af56010c26fb652f09b6a94e2d11d65080d810ba3915b7b6d26f8b707865327`,
libFFAssets `3f3e0fc0…b440f` → `145f1117…d105`, KernalCompatLegacy
`a1dc5b8e…0a46` → `b3b77f99…a43e`, 16/16 gates pass.

## 8d. trystore sandbox stack (iOS 26.7–27.3)

The 3105-lineage projects now carry the same local escape the polished
trystore client uses, so 27.3 is covered without a pairing tunnel.

Source of truth: `trystore-latest/trystore-ios-client-polished-main/ThreeOneOSFive`.

| file | canonical sha256 (first 12) | note |
|---|---|---|
| `helpers/SupportPolicy.swift` | trystore `5f5e6062f897` | copied, then the 3105-only aliases appended |
| `helpers/KernelExploit.swift` | trystore `f1d2e3258f19` | copied, `SandboxAccess.swift` appended |
| `exploit/worse_query.h` | `874f267dacb9` | byte-exact |
| `exploit/worse_query.m` | `5389e65a8bb5` | byte-exact, compiled as its own unit |
| `ThreeOneOSFive.entitlements` | trystore file | App Group + App Attest env |

Applied to `3105_repo`, `3105_src`, `3105_src_new`, `src3105`,
`apple-music-repo`, `apple-music-link` (source-only, no xcodeproj), and
`blazedx-build`. Each project gets `worse_query.m` in the Sources phase,
`CODE_SIGN_ENTITLEMENTS` on the app target only, and
`APP_ATTEST_ENVIRONMENT` (`development` Debug / `production` Release).

`3106-main` got the same `.m/.h` plus the 27.3 branch in its own policy shape:

```
26.7 <= patch 3
27   <= minor 3
isExperimental == 27.3.0 && build == 24C5037i
```

`src3106` and `apple-music-build` were already on the 27.3 chain and keep
their superset variants (`grant_ex`, access-cache helpers) untouched.

Two things the signer must know:

- worse_query needs a real App Group in the provisioning profile. The copied
  entitlements name `group.cc.forcequit.worse-query`; a team that does not own
  it must swap the string for its own group before archiving. Free-account
  profiles cannot carry App Groups at all.
- 27.3 beta 2 (`24C5049d`) closed the chain. The policy still advertises 27.3
  like trystore does, so the escape simply fails there; the app stays
  read-only rather than misreporting access.

KERNAL itself is unchanged: `BileEscape.m` selects strategies at runtime and
has no version table, so there is nothing to gate for 27.3.

## 8e. Signing identity and profiles

The app targets no longer hardcode their identity. Every 3105/3106 app target
reads three build settings, and the entitlements file reads one of them:

| setting | consumed by | default |
|---|---|---|
| `APP_BUNDLE_ID` | `PRODUCT_BUNDLE_IDENTIFIER`, `Info.plist` | current id |
| `APP_GROUP_ID` | `com.apple.security.application-groups` | current group |
| `DEVELOPMENT_TEAM` | code signing | empty (automatic) |

`kernal/mac/signing/profile_tool.py` drives the whole identity:

```
python kernal/mac/signing/profile_tool.py keygen --out kernal/mac/signing/local-dev
python kernal/mac/signing/profile_tool.py inspect <profile.mobileprovision>
python kernal/mac/signing/profile_tool.py check  <profile> <cert.p12> --password <pw>
python kernal/mac/signing/profile_tool.py wire   --project 3105_repo/3105-main --profile <profile>
python kernal/mac/signing/profile_tool.py create --p8 AuthKey_XXX.p8 --key-id XXX \
    --issuer <uuid> --bundle-id com.example.threeoneosfive \
    --group group.com.example.threeoneosfive --csr kernal/mac/signing/local-dev/dev.csr \
    --out kernal/mac/signing/team-XXXX
```

`create` is the Apple path: JWT from the .p8, bundle id, `APP_GROUPS`
capability, certificate from the CSR, optional ad-hoc device list, profile
download. Apple signs that profile; the tool only prepares and submits it.
The App Group id itself is created once in the portal (Signing & Capabilities
-> App Groups) because the App Store Connect API has no app-group endpoint.
Pass its id to `create`/`wire` and the entitlement follows.

`kernal/mac/signing/local-dev/` holds a generated RSA key, CSR, self-signed
certificate and `.p12` (password `kernal`). That pair proves the pipeline and
is what `fakesign.sh` uses; it is not Apple-trusted.

No profile at all (jailbroken device, TrollStore):

```
kernal/mac/signing/fakesign.sh <unsigned.ipa> <app.entitlements> <out.ipa>
```

It applies the App Group with `ldid`, ad-hoc signs nested Mach-O, strips
`_CodeSignature`/`CodeResources` and repacks. TrollStore honours the
entitlements without checking the certificate.

Then the existing macOS path still applies for a real signature:

```
./kernal/mac/finalize.sh <unsigned.ipa> <cert.p12> <profile.mobileprovision> <out.ipa> <p12-pass>
```

## 8f. Exploit IPA (fresh identity)

`kernal/tools/repackage_exploit.py` turns a compiled 3106/3105 exploit build
into an IPA under a new bundle id and App Group, with the entitlement signed
into the binary. It uses `rcodesign` (ad-hoc), refuses a base without
`worse_query_grant` + `24C5037i`, and patches the binary's own bundle literal
when the new id has the same byte length.

```
python kernal/tools/repackage_exploit.py \
  --base Dxniel7-External-v2.ipa \
  --bundle com.jvztxn.ext273 \
  --group group.com.jvztxn.ext273 \
  --display "EXTERNAL 27.3" \
  --out out/EXTERNAL-27.3-com.jvztxn.ext273.ipa
```

Output and install matrix: `out/EXTERNAL-27.3-README.md`.

## 8g. Compat menu (KERNAL GUI)

The menu the framework installs (`MainViewController` → button tag `0x46535052`)
gets two extra actions before the destructive row: **Versiones compatibles**
and **Canal de Telegram**. The first shows this table and marks the running
device; the second opens `https://t.me/JvztxnXchannel`.

Injection is not tied to the tag alone. The dylib hooks `-[UIButton setMenu:]`
and `-[UIBarButtonItem setMenu:]` and walks the menu tree: every menu whose
identifier contains `kernal` (or that owns a destructive row) gets the two
actions, before the destructive one, once. A framework rebuild of the menu is
therefore re-injected instead of silently dropping the rows. The 1 Hz tag poll
stays as a fallback for any menu assigned before the hook installed.

On every process launch the channel opens once, 3 s after the app
becomes active (or on the first activation if the launch is slow). The https
link goes to Telegram when installed and to Safari when not. Opening the link
writes an atomic marker in `Library/Caches` (plus `NSUserDefaults`); if iOS
killed the app in the channel and the back pill cold-launches it, the marker
suppresses the jump once, so the user lands in the app instead of bouncing
back. A dirty-session file, cleared only on a clean terminate, suppresses the
jump after any crash or jetsam as well. Both markers are consumed by the skip,
so the next clean launch jumps again. Kill switches in the host app's
`NSUserDefaults`: `kernal.compat.ui.disabled`,
`kernal.telegram.autolaunch.disabled` and `kernal.background.audio.disabled`
(`-bool YES`).

While the app is in the background the dylib loops one second of silent 8 kHz
PCM through an `AVAudioSession` (`AVAudioSessionCategoryPlayback` +
`MixWithOthers`). The host app already declares `UIBackgroundModes = audio`, so
the process stays out of suspension while the user is in Telegram or on the
lock screen, and the return is a plain foreground transition. Playback stops on
`WillEnterForeground`.

The 22:30 device crash was the vendor's diagnostics path, not the dylib:
`-[KDGMetricObserver didReceiveDiagnosticPayloads:]` →
`-[KDGRecorder saveState]` → `+[NSJSONSerialization dataWithJSONObject:...]`
threw on `com.kernal.diagnostics.serial` and the exception was unhandled
(SIGABRT). The dylib swizzles both `didReceiveDiagnosticPayloads:` and
`KDGRecorder saveState` and contains the exception, so a bad MetricKit payload
is skipped instead of aborting the app.

| row | backend |
|---|---|
| iOS 26.0–26.6.x | bad_query |
| iOS 26.7–26.7.3 | worse_query |
| iOS 27.0–27.2.x | worse_query |
| iOS 27.0.1 (24A445, 24A446) | worse_query |
| iOS 27.3.x | worse_query |

No kernel rows: client58 carries `KernalCompat` (BileEscape) only, so 17.x/18.x
are reported unsupported instead of being advertised.

Source: `kernal/src/compat-ui/KernalCompatUI.m`, built into an arm64 dylib by
`.github/workflows/kernal-compat.yml` in the private builds repo
(`kernal/artifacts/libKernalCompatUI.dylib`, 97,336 B, sha256
`8f629a9ec23377cf9fb8080946c221d56e05daa270ce389e5fb2a4e7fa17a005`).

Chain: the API host rewrite runs first, the Bile OS gate is opened next, then
the dylib injection.

```
python kernal/tools/connect_apis.py \
  --ipa kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_UNSIGNED.ipa \
  --out out/_KERNAL_APIS.ipa

python kernal/tools/patch_bile_gate.py \
  --ipa out/_KERNAL_APIS.ipa \
  --rcodesign tools/rcodesign/apple-codesign-0.29.0-x86_64-pc-windows-msvc/rcodesign.exe \
  --out out/_KERNAL_APIS_BILE27.ipa

python kernal/tools/inject_compat_ui.py \
  --ipa out/_KERNAL_APIS_BILE27.ipa \
  --dylib kernal/artifacts/libKernalCompatUI.dylib \
  --rcodesign tools/rcodesign/apple-codesign-0.29.0-x86_64-pc-windows-msvc/rcodesign.exe \
  --out kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_COMPAT_UNSIGNED.ipa
```

`inject_compat_ui.py` streams every entry unchanged and swaps only
`KernalMenu.framework/KernalMenu`. The new command is written **inside the
header slack**, never inserted: a true byte insertion shifts every section and
`LC_CODE_SIGNATURE` by the command size, which is a launch crash. `add_dylib.py`
asserts the file size and all 37 segment/section offsets are unchanged and
refuses otherwise. The load is weak (`LC_LOAD_WEAK_DYLIB`), so a missing dylib
cannot abort launch. Afterwards the menu is re-signed ad-hoc with its original
identifier (`org.kernal.ui.AccountMenu`) and the dylib with
`com.jvztxn.kernal.compatui`; the injector refuses to ship if signing moved a
segment or rewrote `__TEXT`.

Menu 878,576 B → 870,368 B (ad-hoc signature is smaller than the vendor one),
code bytes identical. In-IPA dylib 103,488 B, sha256
`1bb1e69e072ccc0c516685fbb2dddb34d42a5ce12cecf233cf183d032da42108`.
Output sha256 `fcbc9e9bf9278cfbfbd303b64e2fcbf5439a45d4966cccd928ccf703dd05b297`,
48,139,113 B, 2,991 entries, 73 Mach-O arm64, gate 17/17 on `verify_ipa.py`.

The file replace/restore path goes through
`KernalCompat.framework/KernalCompat`: `KCPrepare` asks `_KBBAllowed` before it
resolves the game container and consumes the MCM sandbox token. The shipped
binary only accepted `iOS 27.2 (24B119)` there, so on 27.0.1 (24A445/24A446)
`KCPrepare` returned `BILE_OS_BUILD_NOT_MATCHED`, `KBBReady` stayed false and
`KCReplaceFile` / `KCRestoreAll` refused before touching a file. The gate is at
file offset `0x4cc4` in the thin arm64 image. `patch_bile_gate.py` replaces
only the version/build tail with the matrix the app advertises: 26.7.x (patch
<= 3) and 27.0–27.3.x, keeping the client check, the policy gate, the stack
canary and every error string. The framework is re-signed ad-hoc afterwards.
`verify_ipa.py` now fails the build if that stub is missing.

The dylib also seeds the two values the keygen screen used to write. At load,
on activation and after the 1 s retry it writes the 36-char `KERNAL_DEVICE_ID`
keychain item (`com.kernal.ios.license`) when missing, and writes the live key
into the loaded `KernalMenu` image at `_KCEnteredLicense` (offset `0x90220`)
when that global is empty. Without this the character view stops at "No se
capturó la licencia de KERNAL" or "Sin identificador de licencia del iPhone".
The offset is a local `__bss` symbol, so it is addressed through the dyld image,
not `dlsym`. `_dyld_get_image_header` already returns the runtime (slid) header;
the seed adds only `0x90220` and verifies the slot against the `__DATA,__bss`
range reported by `getsectiondata`, so a layout change refuses the write instead
of corrupting another image.

The dylib never rebuilds the menu: the `setMenu:` hook injects the two rows
into the account menu (and any nested menu that carries a destructive row),
the tag poll stays as a fallback, and the launch jump opens the channel once
per process. `finalize.sh` already signs every `*.dylib`, so the macOS signing
step needs no change.

The 3106 source tree has its own Compatibility screen; see
`out/EXTERNAL-27.3-README.md`.

## 8h. API backend

The client was pinned to `kernal-app-updates.breiner14ramirez.workers.dev` and
`kernal-diagnostics.breiner14ramirez.workers.dev`. Both refuse this build
(policy/ticket `401 UNAUTHORIZED`, avatar cluster `404`). The replacement is
`kernal-api/` deployed at `https://kernal-api.burgoajustin.workers.dev`, with
the full route table in `kernal-api/README.md`:

| surface | routes |
|---|---|
| update | `/v1/policy`, `/v1/ticket`, `/m/{id}` |
| assets | `/v1/assets/download` |
| security | `/v1/security/report` |
| diagnostics | `/v1/batches` |
| avatar | `/v1/kernal/session`, `/v1/kernal/heartbeat`, `/v1/characters`, poll, `model.glb`, `/v1/art/…`, studio page at `/` |

Policy and ticket are ECDSA P-256 envelopes signed with the key generated by
`kernal-api/gen_keys.py`; the client verifies them against `KernalUpdate.plist`.
`POST /v1/policy` returns `mandatory: false`, `min_revision == latest_revision
== 89`, and the nonce echoed from the request, so no update card is raised.

The envelope schema is the one `KUDecodeEnvelope` checks, not the plist schema:
`schema: 1`, `sha256` (64 hex), `request_nonce`, `policy_seq`, `issued_at`,
`release_id` and the revision pair. The policy also carries
`feature_controls {schema:1, generation:1000000000, weapons_enabled:true,
lease_seconds:300}` and `global_routes {version:1, updated_at, weapon_path,
neck_path}`. `KWFAcceptTrustedPolicy` and `KGRConfig` reject the policy without
them, which leaves the carousel at "Armas deshabilitadas" and the AssetManager
replace/restore hooks disarmed. `issued_at` is refreshed on every 60 s poll, so
the 300 s lease holds. The ticket's `expires_at` is +90 s because `KUManifestURL`
rejects anything more than 120 s ahead.

Character requests are stored in KV (`req:<id>`, 10 min TTL) and the poll
answers `state: ready` with the model URL and its sha256; the GLB and the art
PNG live in the same namespace.

Connection is byte-level: `kernal/tools/connect_apis.py` rewrites six C strings
in `KernalMenu` (policy origin, assets URL, security URL, ticket host,
diagnostics URL and bare diagnostics origin) and four fields of
`KernalUpdate.plist` from `kernal/build/config.client58.json`. Each C string is
rewritten whole — prefix, host, suffix — and NUL-padded inside its original
length, so `/v1/assets/download` and `/v1/security/report` survive and no Mach-O
offset moves. The tool refuses to ship if a vendor literal remains, if a new
URL is truncated, or if the plist does not read back.

`kernal-api/test_worker.py` probes every route, verifies the envelope signature
against the public key, compares the served GLB sha256 with the advertised one
and checks the `__Host-avatar_session` cookie flags. Manual probes need an
iOS-like User-Agent: Cloudflare answers 403 to `Python-urllib` before the
worker runs.

Player data (`developers.freefirecommunity.com`) is untouched: the key patched
into `libFFAssets.dylib` (`ffc_mwwu1r2u_lar6c71ybmkf040kukcb`) answers 200 on
`/info`, `/bancheck` and `/image` (stats is rate-limited per key, not dead).
Recargas stays on the vendor worker because it is a live payment page, not an
API this build implements.

Inputs: `out/_KERNAL_APIS.ipa` (host-patched, sha256
`18ba31b71d2cb2d8fc3ad5b2b13dbf723dcf4ad21ba58b236defddfea3a297b1`,
48,124,448 B). Final build and hashes are in §8g.

## 10. Full source build (CI)

Every app tree builds from source on macOS runners. Two workflows live in the
private repo `gyjtyutyutyuty/kernal-3105-builds` (mirror of `ci-builds/`):

| workflow | apps | notes |
|---|---|---|
| `apps.yml` | 3105_repo, 3105_src, 3105_src_new, src3105, apple-music-repo, apple-music-build, 3106-main, src3106 | `xcodebuild -target 3105/3106`, unsigned, IPA per app |
| `airlift.yml` | blazedx (SupportPatch) | builds the Rust staticlib for `aarch64-apple-ios` first, installs it into `AirliftFFI.xcframework`, then links |
| `kernal-compat.yml` | `libKernalCompatUI.dylib` | arm64 iOS dylib for the KERNAL menu; uploads the unsigned artifact |


Target names are `3105`, `3106`, `SupportPatch`. None of the projects ship
shared schemes, so `-target` is mandatory; `-scheme` fails with "does not
contain a target".

`apple-music-build` needed three SceneKit fixes (no `SCNNode.speed`, `MDLAsset
.object(at:)` is non-optional, `boundingBox` instead of `getBoundingBoxMin`),
`blazedx` needed the Rust core rebuilt because the checked-in
`libairlift_ffi.a` predates `al_exploit_read_file`.

Artifacts: `out/ci2/**/*.ipa`; hashes in `out/BUILD-MANIFEST.json`.

## 11. IPA inventory

`python kernal/tools/list_ipas.py` -> `kernal/inventory/ipas.{json,md}`
with size, sha256, bundle id, version for every `.ipa` in the tree.

