# KERNAL client58

Private source, build pipeline and live backend for the KERNAL client58 build of
Documentos/Filza `5.16.27543` (bundle `com.apple.mobile.MobileHouseArrest`,
build `27545.89.18`).

Repository: <https://github.com/gyjtyutyutyuty/Jvztxn-KERNAL> (private).


The shipped app runs on iOS 26.0 through 27.3 beta 1 (`24C5037i`) through the
`KernalCompat` (BileEscape) sandbox backends. There is no kernel chain in this
client, so 17.x and 18.x are reported unsupported instead of advertised.

## Layout

| path | contents |
|---|---|
| `kernal/` | build pipeline, patches, Mach-O tooling, compat UI source, signed/unsigned artifacts |
| `kernal-api/` | Cloudflare Worker control plane (`kernal-api.burgoajustin.workers.dev`) |
| `ci/` | copy of the CI repository (`gyjtyutyutyuty/kernal-3105-builds`) that compiles the compat dylib and the 3105/3106 apps |
| `out/` | top-level build outputs and receipts |
| `kernal/BUILD.md` | full build documentation, sections 8g (compat menu) and 8h (API backend) |
| `kernal-api/README.md` | worker routes, KV assets, key handling |

## Final artifact

```
kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_COMPAT_UNSIGNED.ipa
sha256  1502e9060c53447a8106b67b73f117a62be4a562b9cba1a24a66aa480d7235ac
bytes   48,141,937
```

This build seeds the menu's `_KCEnteredLicense` and the `KERNAL_DEVICE_ID`
keychain item at launch, and the policy now carries `feature_controls` plus
`global_routes`, so the character view and the weapon replace/restore path work
without the keygen screen.

2,991 zip entries, 73 arm64 Mach-O binaries, ad-hoc signatures on `KernalMenu`
and `libKernalCompatUI.dylib`. The app itself is left unsigned for TrollStore or
`kernal/mac/finalize.sh` (p12 + matching profile).

## Build chain

```
python kernal/tools/build_ipa.py
python kernal/tools/patch_nokey.py
python kernal/tools/patch_menu_gate.py
python kernal/tools/patch_player_key.py
python kernal/tools/connect_apis.py --ipa ... --out out/_KERNAL_APIS.ipa
python kernal/tools/inject_compat_ui.py --ipa out/_KERNAL_APIS.ipa \
  --dylib kernal/artifacts/libKernalCompatUI.dylib \
  --rcodesign tools/rcodesign/.../rcodesign.exe \
  --out kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_COMPAT_UNSIGNED.ipa
```

`connect_apis.py` rewrites the menu origin, assets, security and diagnostics
strings plus the four `KernalUpdate.plist` fields from
`kernal/build/config.client58.json`. `inject_compat_ui.py` appends the weak
`LC_LOAD_DYLIB` inside the `KernalMenu` header slack, re-signs the menu and the
dylib ad-hoc, and refuses to ship if any segment moves.

## Live backend

`kernal-api/worker.js` serves the update policy and ticket (ECDSA P-256
envelopes, `mandatory: false`, revision 89), asset blobs from KV
(`KERNAL_ASSETS`), security and diagnostics sinks, and the avatar/character
flow (`/v1/kernal/session`, `/heartbeat`, `/v1/characters`, poll, `model.glb`,
`/v1/art/...`, studio page at `/`).

Deploy with the worker config, not the parent one:

```
cd kernal-api
wrangler deploy --config wrangler.toml
python test_worker.py
```

The player API stays on `developers.freefirecommunity.com` with the live
credential from `kernal/build/config.client58.json`.

## Compat UI (`libKernalCompatUI.dylib`)

Injected into `KernalMenu`:

- adds **Versiones compatibles** and **Canal de Telegram** to the account menu
  through a `-[UIButton setMenu:]` hook keyed on the `kernal.account-menu.v1`
  identifier, with a tag poll as fallback;
- opens `https://t.me/JvztxnXchannel` once per launch after activation, with an
  atomic return marker plus dirty-session marker so a cold relaunch from the
  channel does not bounce back into Telegram;
- loops silent PCM through `AVAudioSession` while backgrounded, keeping the
  process alive in Telegram and on the lock screen (the host app declares
  `UIBackgroundModes = audio`);
- wraps `-[KDGMetricObserver didReceiveDiagnosticPayloads:]` and
  `-[KDGRecorder saveState]` so a MetricKit payload that
  `NSJSONSerialization` cannot encode no longer aborts the app.

Source: `kernal/src/compat-ui/KernalCompatUI.m`.
Build workflow: `ci/.github/workflows/kernal-compat.yml`.

## Kill switches

`NSUserDefaults` on the host app bundle:

```
kernal.compat.ui.disabled            -bool YES   menu work off
kernal.telegram.autolaunch.disabled  -bool YES   launch jump off
kernal.background.audio.disabled     -bool YES   background keep-alive off
```

## Verification

```
python kernal/tools/verify_ipa.py <ipa>        # 16/16
python kernal/tools/verify_drop.py             # 156/156
python kernal-api/test_worker.py               # 0 failures
```
