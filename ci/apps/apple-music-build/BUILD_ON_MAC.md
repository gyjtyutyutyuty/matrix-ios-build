# Build Apple Music target 3105 on macOS

## Project status

This repository's app target is `3105` in `ThreeOneOSFive.xcodeproj`, using the shared `3105` scheme. The existing Apple Music UI and patch assets are retained. The target's minimum deployment setting remains **iOS 16.0**.

The sandbox used for source inspection is Linux and does not have Apple's Xcode/iOS SDK. Run the archive steps below on a Mac with Xcode; no installable iOS archive can be produced by the Linux sandbox.

## Requirements

- macOS with Xcode and the iOS platform components installed.
- A writable checkout of this repository.

## Unsigned archive and IPA

From the repository root:

```bash
chmod +x ./build_unsigned.sh ./build_esign_ready_ipa.sh
./build_unsigned.sh
./build_esign_ready_ipa.sh
```

`build_unsigned.sh` archives scheme `3105` with code signing disabled and creates:

```text
build/apple-music.xcarchive
build/apple-music-unsigned.ipa
```

The validation script checks the IPA structure and confirms it contains the `3105` executable without an embedded provisioning profile or code signature. The unsigned IPA is not directly installable; sign it with a certificate and matching provisioning profile appropriate for the intended device and distribution method.

## Xcode settings

| Setting | Value |
|---|---|
| Project | `ThreeOneOSFive.xcodeproj` |
| Scheme / target | `3105` |
| Display name | Apple Music |
| Minimum iOS | 16.0 |
| Marketing version | 1.1.2 |
| Build number | 8 |
| Executable | `3105` |
| Bundle identifier | `com.apple.mobile.MobileHouseArrest` |

Protected patch operations are gated separately by exact verified version/build entries in `ThreeOneOSFive/helpers/SupportPolicy.swift`; unlisted builds are not assumed to be compatible. The verified patch matrix is iOS 17.0–17.7.2, iOS 18.0–18.7.1, and iOS 26.0–26.7.

## Codemagic

The `apple_music_unsigned_ipa` workflow in `codemagic.yaml` archives the `3105` scheme, validates the unsigned IPA, and uploads the build logs and artifacts.
