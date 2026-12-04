#!/usr/bin/env bash
# Sign and package a KERNAL client IPA on macOS.
#
#   ./finalize.sh <unsigned.ipa> <cert.p12> <profile.mobileprovision> <out.ipa> [p12-password] [probe-binary]
#
# Signs nested code bottom-up (no --deep), verifies strict, runs the native
# integrity probe when supplied, then writes a zip-deflate IPA with the
# Payload/ directory at the archive root.
set -euo pipefail

IPA=${1:?unsigned ipa}
P12=${2:?p12}
PROFILE=${3:?mobileprovision}
OUT=${4:?output ipa}
P12PASS=${5:-}
PROBE=${6:-}

WORK=$(mktemp -d "${TMPDIR:-/tmp}/kernal-sign.XXXXXX")
KEYCHAIN=$(mktemp "${TMPDIR:-/tmp}/kernal-keychain.XXXXXX-db")
trap 'rm -rf "$WORK" "$KEYCHAIN" "$KEYCHAIN"-db' EXIT

unzip -q "$IPA" -d "$WORK"
APP=$(find "$WORK/Payload" -maxdepth 1 -name '*.app' | head -1)
[ -n "$APP" ] || { echo "no .app under Payload/" >&2; exit 1; }

# throwaway keychain: the identity never touches the login keychain
security create-keychain -p "" "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "" "$KEYCHAIN"
security import "$P12" -k "$KEYCHAIN" -P "$P12PASS" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "" "$KEYCHAIN" >/dev/null
IDENTITY=$(security find-identity -v -p codesigning "$KEYCHAIN" | awk '/[0-9A-F]{40}/ {print $2; exit}')
[ -n "$IDENTITY" ] || { echo "no codesigning identity in p12" >&2; exit 1; }
echo "identity $IDENTITY"

security cms -D -i "$PROFILE" > "$WORK/profile.plist"
/usr/libexec/PlistBuddy -x -c 'Print :Entitlements' "$WORK/profile.plist" > "$WORK/ent.plist"

sign() {
  /usr/bin/codesign --force --timestamp=none --keychain "$KEYCHAIN" \
    --sign "$IDENTITY" --entitlements "$WORK/ent.plist" "$@"
}

# bottom-up: dylibs and framework binaries, then bundles, then the app
find "$APP" -type f \( -name '*.dylib' -o -perm +111 \) -not -path '*/_CodeSignature/*' | while read -r bin; do
  case "$bin" in
    *.dylib|*/KernalMenu|*/KernalCompat|*/KernalCompatLegacy|*/KernalActivationGuard|*/KernalPairingHost|*/KernalPairingModel|*/TVNativeInt|*/Filza|*/FilzaHelper|*/FilzaWebDAVServer)
      sign "$bin" ;;
  esac
done

find "$APP/Frameworks" "$APP/PlugIns" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | while read -r bundle; do
  sign "$bundle"
done

sign "$APP"

/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP"
echo "codesign strict: ok"

if [ -n "$PROBE" ]; then
  "$PROBE" "$APP" | tee "$WORK/probe.json"
  grep -q '"valid":true' "$WORK/probe.json" || { echo "native integrity rejected" >&2; exit 1; }
fi

rm -f "$OUT"
( cd "$WORK" && zip -qry -1 "$OUT" Payload )
shasum -a 256 "$OUT"
echo "wrote $OUT"
