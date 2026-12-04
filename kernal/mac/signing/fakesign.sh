#!/usr/bin/env bash
# Install path that needs no provisioning profile: TrollStore / ldid.
#
#   ./fakesign.sh <unsigned.ipa> <app.entitlements> <out.ipa>
#
# Applies the App Group entitlement to the main binary, ad-hoc signs every
# nested Mach-O, drops code signatures, and repacks. TrollStore ignores the
# certificate and honours the entitlements, so worse_query gets its group.
set -euo pipefail

IPA=${1:?unsigned ipa}
ENT=${2:?entitlements plist}
OUT=${3:?output ipa}

command -v ldid >/dev/null 2>&1 || {
  echo "ldid not found: brew install ldid" >&2
  exit 1
}

WORK=$(mktemp -d "${TMPDIR:-/tmp}/kernal-fake.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
unzip -q "$IPA" -d "$WORK"

APP=$(find "$WORK/Payload" -maxdepth 1 -name '*.app' | head -1)
[ -n "$APP" ] || { echo "no .app under Payload/" >&2; exit 1; }

is_macho() {
  file -b "$1" 2>/dev/null | grep -q 'Mach-O'
}

# nested code first: dylibs, framework binaries, appex binaries
while IFS= read -r -d '' bin; do
  if is_macho "$bin"; then
    ldid -S "$bin" 2>/dev/null || true
  fi
done < <(find "$APP" -type f \( -name '*.dylib' -o -path '*/Frameworks/*' -o -path '*/PlugIns/*' \) -print0)

find "$APP" -name CodeResources -type f -delete
rm -rf "$APP/_CodeSignature"

# the app binary carries the App Group
ldid -S"$ENT" "$APP"

# keep the bundle id / plist untouched; TrollStore reads them as-is
rm -rf "$WORK/Payload/_CodeSignature"
( cd "$WORK" && zip -qr -X "$OUT" Payload )
echo "wrote $OUT"
