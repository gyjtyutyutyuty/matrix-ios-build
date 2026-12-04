# Build manifest — everything compiled

Source of truth: `out/BUILD-MANIFEST.json` (machine-readable, sha256 per file).

## Exploit IPAs, fresh identity

| file | sha256 | bytes | version | bundle |
|---|---|---|---|---|
| `out/EXTERNAL-27.3-src-com.jvztxn.ext273.ipa` | `1b013a70ca52a878685f150cc311a3b272f6535e89d13be23ad7b270470ffbdd` | 5,895,263 | 3.2.8 | `com.jvztxn.ext273` |
| `out/EXTERNAL-27.3-com.jvztxn.ext273.ipa` | `784435cca589e22549f81bc966c336d73a46956f3546e1cecf107ef6e9d65e19` | 23,404,351 | 3.2.8-v2 | `com.jvztxn.ext273` |

`-src-` is compiled from `src3106` in this session; the other is the vendor
3.2.8-v2 binary repackaged (carries the video backdrops). Both:

- App Group `group.com.jvztxn.ext273` in the CodeDirectory (blobs 5 + DER 7)
- ad-hoc signature, identifier = new bundle, `team_name JVZTXN`
- `24C5037i`, `worse_query_grant`, `worse_query_grant_ex` present
- old bundle literal `com.qingtang.3106` fully gone (same-length rewrite)
- no license/keygen gate in the source build

## CI matrix (from source, unsigned)

`gyjtyutyutyuty/kernal-3105-builds`, run 47215768044 — 8/8 success:

| app | version | bytes | markers |
|---|---|---|---|
| 3105_repo | 2.0 | 3,803,622 | worse_query_grant, 24C5037i |
| 3105_src | 2.0 | 3,803,623 | worse_query_grant, 24C5037i |
| 3105_src_new | 2.0 | 3,803,630 | worse_query_grant, 24C5037i |
| src3105 | 2.0 | 3,803,621 | worse_query_grant, 24C5037i |
| apple-music-repo | 2.0 | 3,803,647 | worse_query_grant, 24C5037i |
| apple-music-build | 1.1.2 | 9,156,638 | worse_query_grant, 24C5037i |
| 3106-main | 3.1.12 | 3,930,623 | worse_query_grant |
| src3106 | 3.2.8 | 5,771,958 | worse_query_grant, worse_query_grant_ex, 24C5037i |

`blazedx` (SupportPatch, 1.1.1, 8,480,507 B) comes from `airlift.yml` run
47216440897, which rebuilds the Rust staticlib (`aarch64-apple-ios`) because
the committed `libairlift_ffi.a` had no `al_exploit_read_file`.

`EXTERNAL-iOS-unsigned.ipa` (1.0, 4,041,156 B) is the external shell from
`stage-app` / `external-ios` run 47213286338.

## KERNAL client58

`kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_UNSIGNED.ipa`
sha256 `4af56010…865327`, 50,052,293 B, 22/22 gates, live `/info` 200.

## Fixes made to get 8/8

- matrix targeted product names instead of `PBXNativeTarget` names → `3105`, `3106`, `SupportPatch`
- `apple-music-build/ThreeOneOSFive/views/DesignSystem.swift`: `override func
  gestureRecognizerShouldBegin`, `isPaused` instead of `SCNNode.speed`,
  `MDLAsset.object(at:)` is non-optional, `node.boundingBox` instead of
  `getBoundingBoxMin`
- blazedx: build Rust before linking; symbol check uses the toolchain `llvm-nm`
  (Apple `nm` cannot read LLVM 23 objects)
