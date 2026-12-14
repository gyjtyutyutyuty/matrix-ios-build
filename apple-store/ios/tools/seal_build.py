"""Seal a built .app: integrity manifest, signature and TLS pins.

    python apple-store/ios/tools/seal_build.py path/to/Nexium.app --pin nexium-edge.burgoajustin.workers.dev

Writes `IntegrityManifest.json` + `IntegrityManifest.sig` into the bundle and,
when `--pin` is given, refreshes `Pins.json` from the live certificate chain.

Order matters: run this AFTER the binary and resources are final and BEFORE
codesign, otherwise adding files invalidates the signature.

The text digest is computed from the on-disk Mach-O. App Store (FairPlay)
builds encrypt __TEXT on disk, so the manifest records `cryptid`; the client
skips the live text comparison when that value is 1.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import plistlib
import socket
import ssl
import struct
import sys
import time
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec, ed25519, rsa

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
LC_ENCRYPTION_INFO_64 = 0x2C

ROOT = Path(__file__).resolve().parents[1]
SECRETS = ROOT / "secrets"
# Info.plist is deliberately absent from the seal: every installer (TrollStore,
# ESign, Feather, AltStore) rewrites it, usually converting the binary plist to
# XML, so hashing it flagged honest installs as tampered. The manifest pins the
# identifier and version instead, which is what a repack would have to change.
SKIP_NAMES = {"IntegrityManifest.json", "IntegrityManifest.sig", "Info.plist"}


def parse_macho(path: Path) -> dict:
    data = path.read_bytes()
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        raise SystemExit(f"not a 64-bit little-endian Mach-O: {path} (magic {magic:#x})")

    ncmds = struct.unpack_from("<I", data, 16)[0]
    cursor = 32
    text = None
    cryptid = 0

    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, cursor)
        if cmd == LC_ENCRYPTION_INFO_64:
            cryptid = struct.unpack_from("<I", data, cursor + 16)[0]
        if cmd == LC_SEGMENT_64:
            segname = data[cursor + 8:cursor + 24].split(b"\x00", 1)[0].decode()
            nsects = struct.unpack_from("<I", data, cursor + 64)[0]
            section_cursor = cursor + 72
            for _ in range(nsects):
                sectname = data[section_cursor:section_cursor + 16].split(b"\x00", 1)[0].decode()
                size = struct.unpack_from("<Q", data, section_cursor + 40)[0]
                offset = struct.unpack_from("<I", data, section_cursor + 48)[0]
                if segname == "__TEXT" and sectname == "__text":
                    text = (offset, size)
                section_cursor += 80
        cursor += cmdsize

    if text is None:
        raise SystemExit("no __TEXT,__text section found")
    offset, size = text
    return {
        "digest": hashlib.sha256(data[offset:offset + size]).hexdigest(),
        "size": size,
        "cryptid": cryptid,
    }


def public_key_digest(cert: x509.Certificate) -> str | None:
    """Match SecKeyCopyExternalRepresentation: raw EC point or PKCS#1 RSA."""
    key = cert.public_key()
    if isinstance(key, ec.EllipticCurvePublicKey):
        numbers = key.public_numbers()
        curve = key.curve
        length = (curve.key_size + 7) // 8
        raw = b"\x04" + numbers.x.to_bytes(length, "big") + numbers.y.to_bytes(length, "big")
        return hashlib.sha256(raw).hexdigest()
    if isinstance(key, rsa.RSAPublicKey):
        der = key.public_bytes(
            serialization.Encoding.DER,
            serialization.PublicFormat.PKCS1,
        )
        return hashlib.sha256(der).hexdigest()
    if isinstance(key, ed25519.Ed25519PublicKey):
        raw = key.public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)
        return hashlib.sha256(raw).hexdigest()
    return None


def fetch_chain(host: str, port: int = 443) -> list[x509.Certificate]:
    context = ssl.create_default_context()
    der_chain: list[bytes] = []
    with socket.create_connection((host, port), timeout=12) as sock:
        with context.wrap_socket(sock, server_hostname=host) as tls:
            verified = getattr(tls, "get_verified_chain", None)
            if verified:
                der_chain = [cert.public_bytes(ssl._ssl.ENCODING_DER) for cert in verified()]
            if not der_chain:
                leaf = tls.getpeercert(binary_form=True)
                if leaf:
                    der_chain = [leaf]
    return [x509.load_der_x509_certificate(blob) for blob in der_chain]


def collect_resources(app: Path) -> dict[str, str]:
    resources: dict[str, str] = {}
    for path in sorted(app.rglob("*")):
        if not path.is_file():
            continue
        relative = path.relative_to(app).as_posix()
        if relative in SKIP_NAMES:
            continue
        if relative.startswith("_CodeSignature/"):
            continue
        if relative == app.stem or relative.endswith("/" + app.stem):
            continue
        if relative.endswith(".dSYM"):
            continue
        # The installer re-signs nested extensions, which rewrites their
        # executable. They run sandboxed with no access to the token or the
        # game container, so they are not part of the trust boundary.
        if relative.startswith("PlugIns/"):
            continue
        resources[relative] = hashlib.sha256(path.read_bytes()).hexdigest()
    return resources


def main(argv: list[str]) -> None:
    parser = argparse.ArgumentParser(description="seal an iOS app bundle")
    parser.add_argument("app", type=Path)
    parser.add_argument("--pin", action="append", default=[], help="host to pin")
    parser.add_argument("--no-resources", action="store_true", help="only seal the text digest")
    args = parser.parse_args(argv)

    app: Path = args.app
    if not app.is_dir():
        raise SystemExit(f"not a directory: {app}")

    binary = app / app.stem
    if not binary.exists():
        candidates = [path for path in app.iterdir() if path.is_file() and path.name != "Info.plist"]
        if not candidates:
            raise SystemExit("executable not found")
        binary = candidates[0]

    macho = parse_macho(binary)

    # Pins are sealed like any other resource, so a swapped Pins.json breaks
    # the manifest instead of quietly disabling pinning.
    if args.pin:
        pins: dict[str, list[str]] = {}
        for host in args.pin:
            try:
                chain = fetch_chain(host)
            except Exception as error:
                raise SystemExit(f"pin fetch failed for {host}: {error}")
            digests: list[str] = []
            for index, cert in enumerate(chain):
                if index == 0:
                    key_digest = public_key_digest(cert)
                    if key_digest:
                        digests.append(key_digest)
                digests.append(hashlib.sha256(cert.public_bytes(serialization.Encoding.DER)).hexdigest())
            pins[host.lower()] = digests
            print(f"  pin {host}: {len(digests)} digests")

        payload = {"hosts": pins, "discretionary": False, "issued": int(time.time())}
        (app / "Pins.json").write_text(json.dumps(payload, indent=2), encoding="utf-8")

    resources = {} if args.no_resources else collect_resources(app)

    # The license verification key ships in the signed manifest instead of the
    # binary. Swapping it now requires re-signing the manifest, which needs the
    # integrity private key that never leaves the build runner.
    license_key = (ROOT / "tools" / "license_public.key").read_text(encoding="utf-8").strip()
    license_bytes = base64.b64decode(license_key)
    if len(license_bytes) != 32:
        raise SystemExit(f"license public key is {len(license_bytes)} bytes, expected 32")

    private = ed25519.Ed25519PrivateKey.from_private_bytes(
        (SECRETS / "integrity_ed25519.key").read_bytes()
    )
    integrity_public = private.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )

    info_path = app / "Info.plist"
    info = plistlib.loads(info_path.read_bytes()) if info_path.exists() else {}

    manifest = {
        "version": 2,
        "build": app.stem,
        "bundle": info.get("CFBundleIdentifier", ""),
        "short": info.get("CFBundleShortVersionString", ""),
        "number": info.get("CFBundleVersion", ""),
        "text": macho["digest"],
        "text_size": macho["size"],
        "cryptid": macho["cryptid"],
        "keys": {
            "license": base64.b64encode(license_bytes).decode(),
            "integrity": base64.b64encode(integrity_public).decode(),
        },
        "resources": resources,
        "issued": int(time.time()),
    }
    manifest_bytes = json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode()

    signature = private.sign(manifest_bytes)

    (app / "IntegrityManifest.json").write_bytes(manifest_bytes)
    (app / "IntegrityManifest.sig").write_text(
        base64.b64encode(signature).decode(), encoding="utf-8"
    )

    print(f"sealed {app.name}")
    print(f"  text  {macho['digest'][:16]}… ({macho['size']} bytes, cryptid {macho['cryptid']})")
    print(f"  files {len(resources)}")


if __name__ == "__main__":
    main(sys.argv[1:])
