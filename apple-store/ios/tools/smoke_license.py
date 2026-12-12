"""End-to-end protocol check against a local license server.

Mirrors the Swift client byte for byte: HKDF key derivation, canonical signing
string, HMAC envelopes, Ed25519 token verification and the decoy surface.

    python apple-store/ios/server/license_server.py --port 8789 &
    python apple-store/ios/tools/smoke_license.py --base http://127.0.0.1:8789
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import secrets
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ed25519
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

ROOT = Path(__file__).resolve().parents[1]
PEPPER = bytes([
    0x9C, 0x1F, 0x44, 0xA2, 0x0B, 0x76, 0xD5, 0x38,
    0xEE, 0x51, 0x27, 0xB9, 0x63, 0x0A, 0xF4, 0x8D,
    0x12, 0xC7, 0x5B, 0x93, 0x2E, 0x68, 0xAB, 0x05,
    0x71, 0xDD, 0x3C, 0x86, 0x9F, 0x40, 0x7A, 0xE1,
])
DEMO = "NEXM-DEMO-2026-0001"
DEVICE = "smoke-device-0001"
USER_AGENT = "Nexium/2.0.0 CFNetwork/1498.700.2 Darwin/23.6.0"


def b64u(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def b64u_decode(text: str) -> bytes:
    padded = text.replace("-", "+").replace("_", "/")
    padded += "=" * ((4 - len(padded) % 4) % 4)
    return base64.b64decode(padded)


def derive(device: str, key: str) -> bytes:
    return HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=PEPPER,
        info=b"nexium.request.v2",
    ).derive(f"{device}|{key.upper()}".encode())


def sign(method: str, path: str, body: bytes, key: str, device: str = DEVICE) -> dict:
    stamp = int(time.time())
    nonce = b64u(secrets.token_bytes(12))
    canonical = f"{method}\n{path}\n{stamp}\n{nonce}\n{hashlib.sha256(body).hexdigest()}"
    mac = hmac.new(derive(device, key), canonical.encode(), hashlib.sha256).digest()
    return {
        "X-Nexium-Sig": b64u(mac),
        "X-Nexium-Nonce": nonce,
        "X-Nexium-Ts": str(stamp),
        "X-Nexium-Device": device,
        "X-Nexium-Build": "2.0.0(17)",
        "Content-Type": "application/json",
    }


def call(base: str, method: str, path: str, body: dict | None, key: str, signed: bool,
         verify: bool, device: str = DEVICE) -> tuple[int, dict, dict]:
    raw = json.dumps(body, separators=(",", ":")).encode() if body is not None else b""
    request = urllib.request.Request(base + path, data=raw if method != "GET" else None, method=method)
    request.add_header("User-Agent", USER_AGENT)
    request.add_header("Accept", "application/json")
    if signed:
        for field, value in sign(method, path.split("?")[0], raw, key, device).items():
            request.add_header(field, value)
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            payload = response.read()
            headers = dict(response.headers)
            status = response.status
    except urllib.error.HTTPError as error:
        payload = error.read()
        headers = dict(error.headers)
        status = error.code

    if verify and headers.get("X-Nexium-Sig"):
        expected = hmac.new(derive(device, key), payload, hashlib.sha256).digest()
        claimed = b64u_decode(headers["X-Nexium-Sig"])
        assert hmac.compare_digest(expected, claimed), "response HMAC mismatch"

    try:
        return status, json.loads(payload), headers
    except json.JSONDecodeError:
        return status, {"raw": payload[:60].decode(errors="replace")}, headers


def fetch_patch(base: str, patch_id: str, key: str, device: str) -> tuple[int, bytes]:
    """Signed GET for a binary package, no JSON envelope to unwrap."""
    path = f"/api/v2/patch/{patch_id}"
    request = urllib.request.Request(base + path, method="GET")
    request.add_header("User-Agent", USER_AGENT)
    request.add_header("Accept", "application/json")
    for field, value in sign("GET", path, b"", key, device).items():
        request.add_header(field, value)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()


def check_patches(base: str, key: str, device: str) -> None:
    catalog_path = ROOT.parent / "patches" / "aim" / "catalog.json"
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    patches = catalog.get("patches") or []
    check("patch catalogue present", bool(patches))

    status, _ = fetch_patch(base, patches[0]["id"], key, device)
    if status == 404:
        # The local reference server has no patch route; it is only served by
        # the worker out of KV.
        print("   patches not served by this server (skipped)")
        return

    failures = []
    for patch in patches:
        status, blob = fetch_patch(base, patch["id"], key, device)
        local = (catalog_path.parent / patch["file"]).read_bytes()
        digest = hashlib.sha256(blob).hexdigest()
        if not (status == 200 and blob == local and digest == patch["sha256"]):
            failures.append(f"{patch['id']}:{status}:{digest[:12]}")
    check("patch packages match catalogue", not failures, " ".join(failures))


def check(name: str, condition: bool, detail: str = "") -> None:
    print(("PASS " if condition else "FAIL ") + name + (f"  [{detail}]" if detail and not condition else ""))
    if not condition:
        raise SystemExit(1)


def main(argv: list[str]) -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", default="http://127.0.0.1:8789")
    args = parser.parse_args(argv)
    base = args.base.rstrip("/")

    public = ed25519.Ed25519PrivateKey.from_private_bytes(
        (ROOT / "secrets" / "license_ed25519.key").read_bytes()
    ).public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)

    # 1. unsigned request is refused
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "activate", "key": DEMO, "device": DEVICE}, DEMO, False, False)
    check("unsigned request refused", status == 401, f"{status} {body}")

    # 2. activation
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "activate", "key": DEMO, "device": DEVICE}, DEMO, True, True)
    check("activate 200", status == 200, f"{status} {body}")
    data = body.get("data") or {}
    check("state active", data.get("state") == "active", str(data))
    token = data.get("token", "")
    check("token has two parts", token.count(".") == 1)

    # 3. token verifies with the pinned key
    payload_b64, sig_b64 = token.split(".")
    payload = b64u_decode(payload_b64)
    signature = b64u_decode(sig_b64)
    ed25519.Ed25519PublicKey.from_public_bytes(public).verify(signature, payload)
    claims = json.loads(payload)
    check("token device bound", claims["device"] == DEVICE)
    check("token key matches", claims["key"] == DEMO)
    check("token features", claims["features"] == ["panel", "store", "stats", "social", "tutorials", "patches"])

    # 4. replay of the same request is refused
    replay_headers = sign("POST", "/api/v2/license", json.dumps({"action": "verify", "key": DEMO, "device": DEVICE}, separators=(",", ":")).encode(), DEMO)
    raw = json.dumps({"action": "verify", "key": DEMO, "device": DEVICE}, separators=(",", ":")).encode()
    for _ in range(2):
        request = urllib.request.Request(base + "/api/v2/license", data=raw, method="POST")
        request.add_header("User-Agent", USER_AGENT)
        for field, value in replay_headers.items():
            request.add_header(field, value)
        try:
            with urllib.request.urlopen(request, timeout=10) as response:
                last = response.status
        except urllib.error.HTTPError as error:
            last = error.code
    check("nonce replay refused", last == 401, str(last))

    # 5. verify + renew
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "verify", "key": DEMO, "device": DEVICE}, DEMO, True, True)
    check("verify 200", status == 200 and (body.get("data") or {}).get("state") == "active", f"{status} {body}")
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "renew", "key": DEMO, "device": DEVICE}, DEMO, True, True)
    check("renew 200", status == 200, f"{status} {body}")

    # 6. wrong key
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "activate", "key": "NEXM-XXXX-XXXX-XXXX", "device": DEVICE}, "NEXM-XXXX-XXXX-XXXX", True, False)
    check("unknown key refused", status == 404, f"{status} {body}")

    # 7. device binding. The demo key is the single credential allowed to rebind
    # (a reinstall must not brick the public demo); every real key is locked to
    # its first device by the same branch, guarded by `key !== DEMO_KEY`.
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "activate", "key": DEMO, "device": "another-device"}, DEMO, True, False, "another-device")
    rebind_token = (body.get("data") or {}).get("token", "")
    check("demo rebind allowed", status == 200 and rebind_token.count(".") == 1, f"{status} {body}")
    claims = json.loads(b64u_decode(rebind_token.split(".")[0])) if rebind_token else {}
    check("rebind token bound to new device", claims.get("device") == "another-device", str(claims))
    # hand the demo key back so the remaining checks run as the smoke device
    call(base, "POST", "/api/v2/license", {"action": "activate", "key": DEMO, "device": DEVICE}, DEMO, True, False)

    # 8. player endpoint
    status, body, _ = call(base, "GET", "/api/v2/player?uid=2579249340&region=BD", None, DEMO, True, True)
    print("   player status", status, (body.get("message") or "ok")[:60])

    # 9. patch packages (worker only; the local reference server has no route)
    check_patches(base, DEMO, DEVICE)

    # 10. decoy surface
    status, body, _ = call(base, "GET", "/api/v1/player", None, DEMO, False, False)
    check("decoy player answers", status == 200 and body.get("ok") is True, str(status))
    status, body, _ = call(base, "POST", "/api/v1/license", {"action": "activate", "key": DEMO, "device": DEVICE}, DEMO, False, False)
    decoy = (body.get("data") or {}).get("token", "")
    check("decoy returns a token", decoy.count(".") == 1)
    try:
        parts = decoy.split(".")
        ed25519.Ed25519PublicKey.from_public_bytes(public).verify(
            b64u_decode(parts[1]), b64u_decode(parts[0])
        )
        valid = True
    except Exception:
        valid = False
    check("decoy token rejected by pinned key", not valid)

    # 11. release
    status, body, _ = call(base, "POST", "/api/v2/license", {"action": "release", "key": DEMO, "device": DEVICE}, DEMO, True, True)
    check("release 200", status == 200 and (body.get("data") or {}).get("state") == "unbound", f"{status} {body}")

    print("\nall protocol checks passed")


if __name__ == "__main__":
    main(sys.argv[1:])
