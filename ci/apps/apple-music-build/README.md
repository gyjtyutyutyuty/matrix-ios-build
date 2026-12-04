# Apple Music Client (target 3105)

This repository contains the Apple Music-branded SwiftUI app built from `ThreeOneOSFive.xcodeproj`, using the shared `3105` scheme and target. The existing Apple Music interface and patch payloads remain in place; the compatibility policy is based on the verified build matrix imported from the selected TryStore project.

## Project contents

- Apple Music home, Files, Patches, Cleaner, Settings, and wallpaper screens.
- Existing patch project workflow and bundled patch assets in `ThreeOneOSFive/Assets.xcassets`.
- Local app-container patch apply and restore for verified iOS builds.
- Localized interface resources and onboarding/settings compatibility information.

## iOS compatibility

The app's **minimum deployment target remains iOS 16.0**. That is the installation/runtime floor; protected patch operations are enabled only for OS version/build pairs listed in `ThreeOneOSFive/helpers/SupportPolicy.swift`.

The current policy activates exact verified builds at runtime and then falls back to the upstream range matrix: iOS 17.0–17.7.x, iOS 18.0–18.7.1, iOS 26.0–26.6.1, and iOS 27 beta builds `24A5355q`, `24A5370h`, `24A5380h`, `24A5390f`. Kernel-exploit applicability follows the same matrix.
## Build

On macOS with Xcode and the iOS platform components installed:

```bash
./build_unsigned.sh
./build_esign_ready_ipa.sh
```

The unsigned archive and IPA are written to `build/apple-music.xcarchive` and `build/apple-music-unsigned.ipa`. See [BUILD_ON_MAC.md](BUILD_ON_MAC.md) for details. Codemagic performs the same unsigned archive/IPA validation on pushes to `main`.

## Package repository sources

The upstream `3105` package-repository subsystem is compiled into this build so the
project tree matches upstream one-for-one:

- `PackageRepositoryStore` handles remote source lists, catalogs, download state and install receipts.
- Patch packages downloaded from a repository hand off to `PatchProjectStore.importPackage(data:password:origin:)`, which spools the payload and runs the normal `.3105` import pipeline (password prompts included).
- Wallpaper `.tendies` packages import through `WallpaperPackageStore`, tagged with the repository identity so re-installs replace the previous copy.
- The Apple Music home screen, patch toggles and existing navigation are unchanged; the repository screens are available to code that presents them but are not added to the shipped UI.
- Source guide: [docs/REPOSITORY_GUIDE.vi.md](docs/REPOSITORY_GUIDE.vi.md), package format: [docs/PATCH_GUIDE.md](docs/PATCH_GUIDE.md).
