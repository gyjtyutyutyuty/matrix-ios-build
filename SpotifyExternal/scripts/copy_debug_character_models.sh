#!/usr/bin/env bash
set -euo pipefail

# External iOS ships the two hero meshes as part of the offline library, so the
# character stage renders before any network call. Set
# JVZTXN_BUNDLE_CHARACTERS=0 to restore the feed-only archive behaviour, where
# clear meshes must never enter the IPA.
if [[ "${JVZTXN_BUNDLE_CHARACTERS:-1}" != "1" && "${CONFIGURATION:-}" != "Debug" ]]; then
  exit 0
fi

: "${SRCROOT:?Xcode did not provide SRCROOT}"
: "${TARGET_BUILD_DIR:?Xcode did not provide TARGET_BUILD_DIR}"
: "${UNLOCALIZED_RESOURCES_FOLDER_PATH:?Xcode did not provide the app resource path}"

source_dir="$SRCROOT/ThreeOneOSFive/CharacterModels"
destination="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/CharacterModels"

if [[ ! -d "$source_dir" ]]; then
  echo "error: character source assets are missing at $source_dir" >&2
  exit 1
fi

# The copy phase runs after Resources, so a stale folder from the previous
# build is replaced rather than merged with removed files.
mkdir -p "$(dirname "$destination")"
rm -rf "$destination"
cp -R "$source_dir" "$destination"
echo "Copied character models to $destination"
