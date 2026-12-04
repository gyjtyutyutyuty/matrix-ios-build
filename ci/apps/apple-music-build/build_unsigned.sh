#!/bin/bash
set -euo pipefail

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Error: xcodebuild is required. Run this script on macOS with Xcode installed." >&2
  exit 127
fi
if ! command -v plutil >/dev/null 2>&1; then
  echo "Error: plutil is required. Run this script on macOS with Xcode installed." >&2
  exit 127
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$ROOT/ThreeOneOSFive.xcodeproj"
SCHEME="3105"
BUILD_DIR="$ROOT/build"
ARCHIVE="$BUILD_DIR/apple-music.xcarchive"
IPA="$BUILD_DIR/apple-music-unsigned.ipa"

# Validate the shared scheme and required source assets before deleting old output.
xcodebuild -project "$PROJECT" -scheme "$SCHEME" -showBuildSettings >/dev/null
for required in \
  "$ROOT/ThreeOneOSFive/Info.plist" \
  "$ROOT/ThreeOneOSFive/Resources/cache_res.CfnFf59sr1SbsqQ6JqTKsEusjKs~3D" \
  "$ROOT/ThreeOneOSFive/Assets.xcassets/APPLE_PATCH_A.dataset/APPLE_PATCH_A.bin"; do
  if [[ ! -f "$required" ]]; then
    echo "Error: required project resource is missing: $required" >&2
    exit 1
  fi
done
for asset in APPLE_PATCH_A APPLE_PATCH_B APPLE_PATCH_C APPLE_PATCH_D APPLE_PATCH_E; do
  required="$ROOT/ThreeOneOSFive/Assets.xcassets/${asset}.dataset/${asset}.bin"
  if [[ ! -s "$required" ]]; then
    echo "Error: encrypted patch asset is missing: $required" >&2
    exit 1
  fi
done

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  archive

APP="$ARCHIVE/Products/Applications/3105.app"
if [[ ! -d "$APP" ]]; then
  echo "Error: archived app bundle was not produced: $APP" >&2
  exit 1
fi
if [[ ! -f "$APP/Info.plist" || ! -x "$APP/3105" ]]; then
  echo "Error: archived app is missing its executable or Info.plist." >&2
  exit 1
fi

# The five payloads are encrypted Data Sets compiled into Assets.car.
if [[ ! -s "$APP/Assets.car" ]]; then
  echo "Error: the compiled asset catalog is missing from the archived app." >&2
  exit 1
fi
RAW_PACKAGE="$(find "$APP" -type f \( -name '*.3105' -o -name '*.APPLE' \) -print -quit)"
if [[ -n "$RAW_PACKAGE" ]]; then
  echo "Error: plaintext patch package was bundled unexpectedly: $RAW_PACKAGE" >&2
  exit 1
fi
if [[ ! -f "$APP/cache_res.CfnFf59sr1SbsqQ6JqTKsEusjKs~3D" ]]; then
  echo "Error: required cache_res runtime resource was not bundled in the app." >&2
  exit 1
fi

# Xcode can omit these keys from the processed plist in the unsigned archive.
# eSign importers use them to identify the executable app bundle.
plutil -replace CFBundleExecutable -string 3105 "$APP/Info.plist"
plutil -replace CFBundlePackageType -string APPL "$APP/Info.plist"

mkdir -p "$BUILD_DIR/Payload"
cp -R "$APP" "$BUILD_DIR/Payload/"
(
  cd "$BUILD_DIR"
  /usr/bin/zip -qry "$IPA" Payload
  rm -rf Payload
)

if [[ ! -s "$IPA" ]]; then
  echo "Error: unsigned IPA was not created: $IPA" >&2
  exit 1
fi

echo "Unsigned archive: $ARCHIVE"
echo "Unsigned IPA:     $IPA"
