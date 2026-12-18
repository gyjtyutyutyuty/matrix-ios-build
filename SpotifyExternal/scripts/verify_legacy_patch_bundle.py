#!/usr/bin/env python3
"""Validate public patch feed delivery and package identity.

The feed ships exactly the old External body/shader packages plus the new HOLO
shaders: 13 old External packages and 7 new HOLO shader packages. Nothing is
bundled into the IPA.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ROOT = Path(__file__).resolve().parents[1]
APP_SOURCE = ROOT / "ThreeOneOSFive/ContentView.swift"
PATCH_DIR = ROOT / "feed-source/Patches"
STORE = ROOT / "ThreeOneOSFive/helpers/PatchProjectStore.swift"
LIBRARY = ROOT / "ThreeOneOSFive/helpers/PatchProjectLibrary.swift"
RESOURCE = ROOT / "ThreeOneOSFive/helpers/PatchResourceBundle.swift"
SCREENS = ROOT / "ThreeOneOSFive/views/ExternalScreens.swift"
PROJECTS_VIEW = ROOT / "ThreeOneOSFive/views/PatchProjectsView.swift"
THEME = ROOT / "ThreeOneOSFive/views/ExternalTheme.swift"
INFO = ROOT / "ThreeOneOSFive/Info.plist"
PROJECT = ROOT / "ExternalIOS.xcodeproj/project.pbxproj"
WORKER = ROOT / "feed-worker/worker.js"
PUBLISHER = ROOT / "feed-worker/publish_patches.py"

FEED_URL = "https://spotify-external-feed.burgoajustin.workers.dev"
MAGIC = b"3105PATCH\0"

OLD_EXTERNAL_BODY = {
    "AVATAR TXT",
    "PECHO",
    "CUELLO AIM",
    "DRAG",
    "CUELLO BALAS MAGICAS",
    "CUELLO OB55",
    "PECHO ACTUALIZADO",
    "PECHO SIN CABEZA",
}
OLD_EXTERNAL_SHADERS = {
    "By GueboXit EFECT",
    "Sangrienta By GueboXit",
    "calabaza By GueboXit2",
    "Smoke Nebula",
    "CARABELA By GueboXit",
}
NEW_HOLO_SHADERS = {
    "HOLO AZUL",
    "HOLO BLANCO CELESTE",
    "HOLO PERSONAJE AMARILLO",
    "HOLO PERSONAJES",
    "HOLO RAIMBOW",
    "HOLO RAIMBOW V2",
    "HOLO VERDE",
}
EXPECTED_NAMES = OLD_EXTERNAL_BODY | OLD_EXTERNAL_SHADERS | NEW_HOLO_SHADERS


def fail(message: str) -> None:
    raise SystemExit(f"FAIL: {message}")


def require(condition: bool, message: str) -> None:
    if not condition:
        fail(message)


def open_package(path: Path) -> tuple[bytes, dict, dict]:
    raw = path.read_bytes()
    require(raw.startswith(MAGIC), f"invalid package header: {path.name}")
    envelope = plistlib.loads(raw[len(MAGIC):])
    require(envelope.get("schemaVersion") == 2,
            f"package is not schema 2: {path.name}")
    require(envelope.get("isPasswordProtected") is False,
            f"package is password protected: {path.name}")
    require(envelope.get("wrappingScheme") != "bundle"
            and envelope.get("wrappedContentKey") is None,
            f"package still uses a wrapped bundle key: {path.name}")
    key = envelope.get("publicContentKey")
    require(isinstance(key, bytes) and len(key) == 32,
            f"package has no public content key: {path.name}")
    package_id = str(envelope["packageID"])
    sealed = envelope["encryptedPayload"]
    aad = f"3105PATCH/v2/payload/{package_id}".encode()
    payload = plistlib.loads(AESGCM(key).decrypt(sealed[:12], sealed[12:], aad))
    return raw, envelope, payload["project"]


def payload_fingerprint(project: dict) -> str:
    """Mirror PatchProjectLibrary.projectPayloadFingerprint."""
    digest = hashlib.sha256()

    def feed(value: str) -> None:
        digest.update(value.encode("utf-8"))
        digest.update(b"\0")

    feed("v1")
    feed(str(project.get("id", "")).upper())
    feed(project.get("name", ""))
    for bundle in sorted(project.get("bundleIdentifiers", [])):
        feed("b")
        feed(bundle)
    for directory in sorted(
        project.get("directories", []),
        key=lambda item: (item.get("bundleID", ""), item.get("relativePath", "")),
    ):
        feed("d")
        feed(directory.get("bundleID", ""))
        feed(directory.get("relativePath", ""))
    for rule in sorted(
        project.get("rules", []),
        key=lambda item: (item.get("bundleID", ""), item.get("relativePath", "")),
    ):
        feed("r")
        feed(rule.get("bundleID", ""))
        feed(rule.get("relativePath", ""))
        feed(rule.get("replacementFilename", ""))
        digest.update(hashlib.sha256(rule.get("replacementData") or b"").digest())
    return digest.hexdigest()


def parse_swift_project_ids(library: str) -> dict[str, str]:
    block = re.search(
        r"private static let bundledProjectIDs: \[String: UUID\] = \[(.*?)\n    \]",
        library,
        re.S,
    )
    require(block is not None, "Swift table missing: bundledProjectIDs")
    return dict(re.findall(
        r'"([^"]+)": UUID\(uuidString: "([^"]+)"\)!',
        block.group(1),
    ))


def parse_swift_uuid_table(library: str, name: str) -> dict[str, str]:
    block = re.search(
        rf"private static let {name}: \[UUID: String\] = \[(.*?)\n    \]",
        library,
        re.S,
    )
    require(block is not None, f"Swift table missing: {name}")
    return dict(re.findall(
        r'UUID\(uuidString: "([^"]+)"\)!: "([^"]+)"',
        block.group(1),
    ))


def check_source() -> None:
    app = APP_SOURCE.read_text(encoding="utf-8")
    store = STORE.read_text(encoding="utf-8")
    library = LIBRARY.read_text(encoding="utf-8")
    resource = RESOURCE.read_text(encoding="utf-8")
    screens = SCREENS.read_text(encoding="utf-8")
    projects_view = PROJECTS_VIEW.read_text(encoding="utf-8")
    theme = THEME.read_text(encoding="utf-8")
    pbx = PROJECT.read_text(encoding="utf-8")
    worker = WORKER.read_text(encoding="utf-8")
    publisher = PUBLISHER.read_text(encoding="utf-8")
    with INFO.open("rb") as stream:
        info = plistlib.load(stream)

    entries = json.loads((PATCH_DIR / "manifest.json").read_text(encoding="utf-8"))
    require(isinstance(entries, list) and len(entries) == 20,
            f"expected 20 source manifest entries, found {len(entries) if isinstance(entries, list) else '?'}")
    by_name = {entry["name"]: entry for entry in entries}
    require(len(by_name) == len(entries), "duplicate package name in manifest")
    require(set(by_name) == EXPECTED_NAMES,
            "package set is not exactly 13 old External packages + 7 new HOLO shaders")
    files = {entry["package"] for entry in entries}
    require(len(files) == len(entries), "duplicate package filename in manifest")
    require({path.name for path in PATCH_DIR.glob("*.TRYSTORE")} | {"manifest.json"} ==
            files | {"manifest.json"},
            "source package directory contains unexpected or missing files")

    name_to_id = parse_swift_project_ids(library)
    id_to_filename = parse_swift_uuid_table(library, "canonicalBundledPackageFilenames")
    id_to_fingerprint = parse_swift_uuid_table(library, "bundledPayloadFingerprints")
    require(set(name_to_id) == EXPECTED_NAMES,
            "Swift bundledProjectIDs does not contain exactly the 20 expected packages")
    require(len(id_to_filename) == 20 and len(id_to_fingerprint) == 20,
            "Swift canonical filename/fingerprint tables must have 20 entries")

    for name, entry in sorted(by_name.items()):
        filename = entry["package"]
        path = PATCH_DIR / filename
        require(path.is_file(), f"missing package: {filename}")
        raw, envelope, project = open_package(path)
        digest = hashlib.sha256(raw).hexdigest()
        require(len(raw) == entry["bytes"] and digest == entry["sha256"],
                f"manifest size/hash mismatch: {filename}")
        require(project.get("name") == name,
                f"inner project name mismatch: {filename}")
        package_id = str(project.get("id", "")).upper()
        require(package_id == str(envelope["packageID"]).upper()
                == str(entry["packageID"]).upper(),
                f"package UUID mismatch: {filename}")
        require(name_to_id.get(name) == package_id,
                f"Swift bundledProjectIDs mismatch: {name}")
        require(id_to_filename.get(package_id) == filename,
                f"Swift canonical filename mismatch: {filename}")
        require(id_to_fingerprint.get(package_id) == payload_fingerprint(project),
                f"Swift payload fingerprint mismatch: {filename}")
        require(
            f'BundledPatch(resourceName: "{filename}", projectName: "{name}"' in store,
            f"store catalog is missing {filename}",
        )

    require(len(set(name_to_id.values())) == 20,
            "Swift bundledProjectIDs has duplicate UUIDs")

    require("func installFeedResourcesIfNeeded()" in store,
            "store lacks public feed install entry point")
    require("installLocalPatchesIfNeeded" not in store
            and "installBundledResources" not in store,
            "store still exposes old local/auth install paths")
    require("PatchBundleKeyStore" not in store,
            "store still depends on bundle-key refresh")
    require("PatchResourceBundle.load(" in store
            and "expected: self.game.bundledPatches" in store,
            "store does not load the signed public manifest")
    require("installRemoteFeedPackageIfNeeded" in library
            and "remoteFeedIdentityMatches" in library
            and "projectPayloadFingerprint" in library,
            "remote install is missing canonical identity/fingerprint checks")
    require("PatchBundleKeyStore" not in library,
            "patch library still depends on the bundle key")
    require("decodeBundledResource" not in library.split("static func decodeRemoteFeedPackage", 1)[-1]
            .split("static func isBundledProject", 1)[0],
            "remote feed decode still accepts bundled-resource envelopes")
    require("if let existingURL, fileManager.fileExists(atPath: existingURL.path)" in library,
            "first remote install attempts to read a package before its destination exists")

    require('expectedHost = "spotify-external-feed.burgoajustin.workers.dev"' in resource,
            "resource client host is not the public feed host")
    require("RrxJgZTY9C41WTQyO6+XNHmXp4jI7p6H2ppKwj2qC2o=" in resource,
            "resource client pinned manifest key is missing")
    require("static func authenticatedRequest(" in resource,
            "character vault auth request helper is missing")
    patch_load = resource.split("static func load(expected:", 1)[-1].split(
        "static func verifyManifest", 1
    )[0]
    require("publicRequest(url:" in patch_load
            and "authenticatedRequest" not in patch_load
            and "Authorization" not in patch_load
            and "X-TryStore-Device-ID" not in patch_load
            and "X-TryStore-Feed-Token" not in patch_load,
            "public patch feed sync still uses legacy authenticated requests")
    for required in ("x-trystore-signature", "verifyManifest", "SHA256.hash(data: data)",
                     "isTrustedPackageURL", "data.count == entry.size",
                     "data.count <= maximumPackageSize"):
        require(required in resource,
                f"resource client missing public-feed guard: {required}")

    for label, text, expected in (
        ("ContentView", app, 4),
        ("ExternalScreens", screens, 2),
        ("PatchProjectsView", projects_view, 1),
    ):
        require(text.count("installFeedResourcesIfNeeded()") >= expected,
                f"{label} does not start public feed sync in every entry point")
        require("installLocalPatchesIfNeeded" not in text
                and "installBundledResources" not in text,
                f"{label} still calls the retired local/auth install path")
    require("static let localMode = true" in theme,
            "local licence bypass must stay on for the public build")

    require("Patches in Resources" not in pbx
            and "A7D10000000000000000000B" not in pbx
            and "A7D10000000000000000000C" not in pbx
            and "feed-source" not in pbx,
            "Xcode project still bundles patch sources")
    require(info.get("TRYSTORE_PATCH_FEED_URL") == FEED_URL,
            "Info.plist public feed URL missing or unexpected")

    require("x-trystore-signature" in worker
            and "request.method !== \"GET\" && request.method !== \"HEAD\"" in worker
            and "crypto.subtle.digest(\"SHA-256\"" in worker
            and "digest_mismatch" in worker
            and "Authorization" not in worker,
            "feed worker is not a public signed read-only feed")
    require('PATCH_DIR = ROOT / "feed-source" / "Patches"' in publisher,
            "publisher does not read the relocated source packages")

    print(
        f"PASS: {len(OLD_EXTERNAL_BODY)} old body + {len(OLD_EXTERNAL_SHADERS)} old shader + "
        f"{len(NEW_HOLO_SHADERS)} new HOLO shader packages have matching identities, "
        "fingerprints, and public-feed wiring"
    )


def check_app(app: Path) -> None:
    require(app.is_dir(), f"app bundle missing: {app}")
    info_path = app / "Info.plist"
    require(info_path.is_file(), "Info.plist missing from app")
    with info_path.open("rb") as stream:
        info = plistlib.load(stream)
    require(info.get("TRYSTORE_PATCH_FEED_URL") == FEED_URL,
            "remote patch feed URL missing or unexpected in app")
    forbidden = [path for path in app.rglob("*") if path.is_file()
                 and path.suffix.lower() in {".trystore", ".3105"}]
    require(not forbidden, f"patch package files found in IPA: {forbidden[:3]}")
    require(not (app / "Patches").exists(), "Patches folder still exists in the app bundle")
    print(f"PASS: IPA contains no local patch packages; all {len(EXPECTED_NAMES)} packages are fetched remotely")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", type=Path)
    args = parser.parse_args()
    check_source()
    if args.app:
        check_app(args.app)
