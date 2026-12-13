#!/usr/bin/env python3
"""Static acceptance gate for .NEXIUM packages.

Mirrors PatchPayload.swift: magic, plist envelope, schema, content key,
AES-GCM open with both AAD spellings, payload plist, project id, digest table
and the canonical bundle/path rules.

Two envelope shapes exist on purpose:

* in-band content key  -> the app decrypts and applies the rules itself;
* bundle-wrapped key   -> sealed for the loader, the app only delivers it.

Both are validated; only the in-band shape is decrypted. No secret is needed
for either check.

Usage:
    python tools/verify_packages.py            # every catalog entry
    python tools/verify_packages.py head neck  # selected ids
"""

from __future__ import annotations

import hashlib
import json
import pathlib
import plistlib
import re
import sys
import unicodedata
from uuid import UUID

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
MAGIC = b"3105PATCH\0"
SCHEMA_MIN = 1

BUNDLE_RE = re.compile(r"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$")


def canonical_bundle(value: str) -> bool:
    if len(value.encode()) > 255:
        return False
    if any(ch.isspace() for ch in value):
        return False
    return bool(BUNDLE_RE.fullmatch(value))


def canonical_path(value: str) -> bool:
    if not value or len(value.encode()) > 1024:
        return False
    if value.startswith("/") or "\\" in value or "//" in value:
        return False
    if any(unicodedata.category(ch) == "Cc" for ch in value):
        return False
    parts = value.split("/")
    return all(part and part not in (".", "..") for part in parts)


def load_catalog(index: dict[str, dict]) -> None:
    for name in ("aim", "holo"):
        catalog = ROOT / "patches" / name / "catalog.json"
        if not catalog.exists():
            continue
        data = json.loads(catalog.read_text(encoding="utf-8"))
        entries = data.get("patches") if isinstance(data, dict) else None
        if entries is None and isinstance(data, list):
            entries = data
        entries = entries or []
        for entry in entries:
            patch_id = entry.get("id") or entry.get("name")
            if not patch_id:
                continue
            index[patch_id] = {
                "kind": name,
                "file": entry.get("file") or "",
                "sha256": (entry.get("sha256") or "").lower(),
                "packageID": (entry.get("packageID") or "").upper(),
                "bundle": entry.get("bundle") or entry.get("targetBundle") or "",
            }


def find_package(entry: dict, patch_id: str) -> pathlib.Path:
    if entry["file"]:
        direct = ROOT / "patches" / entry["kind"]
        candidate = direct / entry["file"]
        if candidate.exists():
            return candidate
        matches = list((ROOT / "patches").rglob(entry["file"]))
        if matches:
            return matches[0]
    matches = list((ROOT / "patches").rglob(f"{patch_id}.NEXIUM"))
    if matches:
        return matches[0]
    raise FileNotFoundError(f"{patch_id}: package not found")


def payload_aad(package_id: str, version: int) -> bytes:
    return f"3105PATCH/v{version}/payload/{package_id.upper()}".encode()


def open_payload(ciphertext: bytes, key: bytes, aad: bytes) -> bytes:
    if len(ciphertext) < 12 + 16:
        raise ValueError(f"ciphertext too short: {len(ciphertext)}")
    nonce, sealed = ciphertext[:12], ciphertext[12:]
    return AESGCM(key).decrypt(nonce, sealed, aad)


def verify(patch_id: str, entry: dict) -> list[str]:
    path = find_package(entry, patch_id)
    data = path.read_bytes()
    failures: list[str] = []
    label = path.name

    if not data.startswith(MAGIC) or len(data) <= len(MAGIC):
        return [f"{label}: missing 3105PATCH magic"]

    digest = hashlib.sha256(data).hexdigest()
    if entry["sha256"] and digest != entry["sha256"]:
        failures.append(f"{label}: sha256 {digest} != catalog {entry['sha256']}")
    if not entry["sha256"]:
        failures.append(f"{label}: catalog has no sha256")

    try:
        env = plistlib.loads(data[len(MAGIC):])
    except Exception as error:  # noqa: BLE001 - report exactly what broke
        return failures + [f"{label}: envelope plist: {error}"]

    schema = int(env.get("schemaVersion") or 0)
    if schema < SCHEMA_MIN:
        return failures + [f"{label}: schema {schema}"]
    package_id = str(env.get("packageID") or "").upper()
    if entry["packageID"] and package_id and package_id != entry["packageID"]:
        failures.append(f"{label}: packageID {package_id} != catalog {entry['packageID']}")
    try:
        UUID(package_id)
    except ValueError:
        failures.append(f"{label}: packageID not a UUID: {package_id}")

    if env.get("isPasswordProtected"):
        return failures + [f"{label}: password protected"]
    ciphertext = env.get("encryptedPayload") or b""
    if not ciphertext:
        return failures + [f"{label}: empty payload"]

    scheme = env.get("wrappingScheme")
    sealed = scheme == "bundle"
    if sealed:
        wrapped = env.get("wrappedContentKey") or b""
        if len(wrapped) != 60:
            failures.append(f"{label}: wrappedContentKey is {len(wrapped)} bytes, want 60")
        if env.get("publicContentKey") is not None:
            failures.append(f"{label}: sealed package still exposes a content key")
        return failures  # structural proof only; the loader holds the key

    key = env.get("publicContentKey") or b""
    if len(key) != 32:
        return failures + [f"{label}: publicContentKey missing or {len(key)} bytes"]

    try:
        plain = open_payload(ciphertext, key, payload_aad(package_id, schema))
    except Exception:  # noqa: BLE001 - try the lowercase spelling the loader accepts
        lower = f"3105PATCH/v{schema}/payload/{package_id.lower()}".encode()
        try:
            plain = open_payload(ciphertext, key, lower)
        except Exception as error:  # noqa: BLE001
            return failures + [f"{label}: AES-GCM open failed: {error}"]

    try:
        payload = plistlib.loads(plain)
    except Exception as error:  # noqa: BLE001
        return failures + [f"{label}: payload plist: {error}"]

    project = payload.get("project") or {}
    project_id = str(project.get("id") or "").upper()
    if project_id != package_id:
        failures.append(f"{label}: project id {project_id} != package id {package_id}")

    bundles = set(project.get("bundleIdentifiers") or [])
    directories = project.get("directories") or []
    rules = project.get("rules") or []
    bundles.update(d.get("bundleID") for d in directories)
    bundles.update(r.get("bundleID") for r in rules)
    bundles.discard(None)
    if not bundles:
        failures.append(f"{label}: no bundle identifiers")
    for bundle in bundles:
        if not canonical_bundle(bundle):
            failures.append(f"{label}: bad bundle id {bundle!r}")

    if entry["bundle"] and entry["bundle"] not in bundles:
        failures.append(f"{label}: catalog bundle {entry['bundle']} not in package {sorted(bundles)}")

    digests = payload.get("replacementDigests") or {}
    if len(digests) != len(rules):
        failures.append(f"{label}: {len(digests)} digests for {len(rules)} rules")
    digests_lower = {str(key).lower(): value for key, value in digests.items()}
    if len(digests_lower) != len(digests):
        failures.append(f"{label}: digest keys collide when lowercased")

    seen_ids: set[str] = set()
    seen_targets: set[str] = set()
    total_bytes = 0
    for rule in rules:
        rule_id = str(rule.get("id") or "").upper()
        bundle = rule.get("bundleID") or ""
        relative = rule.get("relativePath") or ""
        filename = rule.get("replacementFilename") or ""
        replacement = rule.get("replacementData") or b""
        total_bytes += len(replacement)

        if bundle not in bundles:
            failures.append(f"{label}: rule {rule_id} bundle not declared")
        if not canonical_path(relative):
            failures.append(f"{label}: rule {rule_id} path {relative!r}")
        if not filename or "/" in filename or "\\" in filename or len(filename.encode()) > 255:
            failures.append(f"{label}: rule {rule_id} filename {filename!r}")
        if rule_id in seen_ids:
            failures.append(f"{label}: duplicate rule id {rule_id}")
        seen_ids.add(rule_id)
        target = bundle + "\0" + relative
        if target in seen_targets:
            failures.append(f"{label}: duplicate target {relative}")
        seen_targets.add(target)

        expected = digests_lower.get(rule_id.lower())
        if expected is None:
            failures.append(f"{label}: rule {rule_id} missing digest")
        elif hashlib.sha256(replacement).digest() != expected:
            failures.append(f"{label}: rule {rule_id} digest mismatch")

    for directory in directories:
        bundle = directory.get("bundleID") or ""
        relative = directory.get("relativePath") or ""
        if not canonical_path(relative):
            failures.append(f"{label}: directory path {relative!r}")
        if any(r.get("bundleID") == bundle and r.get("relativePath") == relative for r in rules):
            failures.append(f"{label}: directory collides with rule {relative}")

    if not failures:
        first = rules[0]["relativePath"] if rules else "—"
        print(
            f"PASS {patch_id:<14} {label:<22} {len(rules)} rule(s) "
            f"{total_bytes:>9} B  {next(iter(bundles))}  {first}"
        )
    return failures


def main() -> int:
    index: dict[str, dict] = {}
    load_catalog(index)
    if not index:
        print("no catalogs found", file=sys.stderr)
        return 2

    wanted = [arg.lower() for arg in sys.argv[1:]]
    selected = {k: v for k, v in index.items() if not wanted or k.lower() in wanted}
    if not selected:
        print(f"nothing matched {wanted}", file=sys.stderr)
        return 2

    failures: list[str] = []
    sealed: list[str] = []
    for patch_id in sorted(selected):
        try:
            found = verify(patch_id, selected[patch_id])
            failures.extend(found)
            if not found:
                path = find_package(selected[patch_id], patch_id)
                env = plistlib.loads(path.read_bytes()[len(MAGIC):])
                if env.get("wrappingScheme") == "bundle":
                    sealed.append(patch_id)
        except Exception as error:  # noqa: BLE001
            failures.append(f"{patch_id}: {error}")

    for failure in failures:
        print(f"FAIL {failure}")
    if sealed:
        print(f"SEALED {', '.join(sorted(sealed))} (bundle key; the loader applies these)")
    print(
        f"\n{len(selected)} package(s) checked, {len(failures)} failure(s), "
        f"{len(sealed)} sealed for the loader"
    )
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
