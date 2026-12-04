#!/usr/bin/env python3
"""Exercise every endpoint the client58 IPA calls and verify the signatures.

    python kernal-api/test_worker.py [--base https://kernal-api.burgoajustin.workers.dev]
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import sys
import urllib.error
import urllib.request

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature

BASE = "https://kernal-api.burgoajustin.workers.dev"
CREDENTIAL = "bgEYLMYFFjmeXLgLj0ecAVDbIXVn4_3rCZwG47HiDy4"
PUBLIC = "BFDVf_1IRzgT7YUX4f94TMVaERrCjdHoM-EsTygkeROozHqw1qW_HBTi7YkGtKRHjMr1duvszJ1C7azSw6Tobws"


def b64url_decode(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def request(method: str, path: str, body=None, headers=None):
    data = None
    hdrs = {"Accept": "application/json", "User-Agent": "Kernal-iOS-Keygen/2.0"}
    if body is not None:
        data = json.dumps(body).encode()
        hdrs["Content-Type"] = "application/json"
    if headers:
        hdrs.update(headers)
    req = urllib.request.Request(BASE + path, data=data, headers=hdrs, method=method)
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        response = opener.open(req, timeout=40)
        return response.status, dict(response.headers), response.read()
    except urllib.error.HTTPError as error:
        return error.code, dict(error.headers), error.read()


def verify_envelope(envelope: dict) -> dict:
    assert envelope["signature_algorithm"] == "ECDSA_P256_SHA256_DER", envelope
    raw = b"\x04" + b64url_decode(PUBLIC)[1:]
    key = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), b64url_decode(PUBLIC))
    payload = b64url_decode(envelope["payload"])
    der = b64url_decode(envelope["signature"])
    assert len(der) <= 80, f"DER too long: {len(der)}"
    key.verify(der, payload, ec.ECDSA(hashes.SHA256()))
    return json.loads(payload)


def main(argv: list[str]) -> int:
    global BASE
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default=BASE)
    args = ap.parse_args(argv)
    BASE = args.base.rstrip("/")

    failures = 0

    def check(name, condition, detail=""):
        nonlocal failures
        if condition:
            print(f"  ok   {name}")
        else:
            failures += 1
            print(f"  FAIL {name} {detail}")

    print("health")
    status, headers, body = request("GET", "/api/health")
    check("GET /api/health", status == 200, status)
    check("json content type", "application/json" in headers.get("Content-Type", ""), headers.get("Content-Type"))

    print("studio")
    status, headers, body = request("GET", "/")
    text = body.decode("utf-8", "replace")
    check("GET /", status == 200, status)
    for marker in ("id=\"uid\"", "id=\"region\"", "id=\"form\"", "kernalStudioReady"):
        check(f"page has {marker}", marker in text)

    print("policy")
    nonce = "11111111-2222-3333-4444-555555555555"
    status, headers, body = request(
        "POST", "/v1/policy", {"client": 5501743, "current_revision": 89, "nonce": nonce},
        {"Authorization": f"Bearer {CREDENTIAL}"},
    )
    check("POST /v1/policy", status == 200, (status, body[:120]))
    if status == 200:
        envelope = json.loads(body)
        check("kid matches", envelope.get("kid") == "905caa64fd69481e0bcc62736ab8bd102ea935c7580f2d9a6c595ffed97a835b")
        payload = verify_envelope(envelope)
        check("policy signature", True)
        check("bundle id", payload["bundle_id"] == "com.apple.mobile.MobileHouseArrest")
        check("revision", payload["current_revision"] == 89)
        check("nonce echoed", payload["request_nonce"] == nonce)
        check("not mandatory", payload["mandatory"] is False)
        check("envelope schema 1", payload["schema"] == 1)
        check("release sha256", len(payload.get("sha256", "")) == 64 and all(c in "0123456789abcdef" for c in payload["sha256"]))
        controls = payload.get("feature_controls", {})
        check("feature schema", controls.get("schema") == 1)
        check("feature generation", isinstance(controls.get("generation"), int) and 1 <= controls["generation"] <= 1000000000)
        check("weapons enabled", controls.get("weapons_enabled") is True)
        check("lease 300", controls.get("lease_seconds") == 300)
        routes = payload.get("global_routes", {})
        check("routes keys", set(routes) == {"version", "updated_at", "weapon_path", "neck_path"})
        check("weapon route", routes.get("weapon_path", "").startswith("Documents/contentcache/Optional/ios/gameassetbundles/shaders."))
        check("neck route", routes.get("neck_path", "").startswith("Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer."))

    print("ticket")
    ticket_nonce = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
    status, headers, body = request(
        "POST", "/v1/ticket", {"expected_release": "kernal-r89-live", "nonce": ticket_nonce},
        {"Authorization": f"Bearer {CREDENTIAL}"},
    )
    check("POST /v1/ticket", status == 200, (status, body[:120]))
    if status == 200:
        payload = verify_envelope(json.loads(body))
        check("ticket kind", payload.get("kind") == "ticket")
        check("ticket schema 1", payload.get("schema") == 1)
        check("ticket nonce", payload.get("request_nonce") == ticket_nonce)
        check("ticket sha256", len(payload.get("sha256", "")) == 64)
        check("ticket expires <= 120s", 0 < payload.get("expires_at", 0) - int(__import__("time").time()) <= 120)
        check("manifest path", payload["manifest_url"].startswith("https://kernal-api.burgoajustin.workers.dev/m/"))

    print("security")
    status, headers, body = request(
        "POST", "/v1/security/report", {"client": 5501743},
        {"Authorization": f"Bearer {CREDENTIAL}"},
    )
    check("POST /v1/security/report", status == 200, status)

    print("diagnostics")
    status, headers, body = request("POST", "/v1/batches", {"events": []})
    check("POST /v1/batches", status == 200, status)

    print("avatar")
    status, headers, body = request("POST", "/v1/kernal/session", {"uid": "x"})
    cookie = headers.get("Set-Cookie", "")
    check("POST /v1/kernal/session", status == 200, status)
    check("__Host-avatar_session", "__Host-avatar_session=" in cookie and "Secure" in cookie, cookie[:80])

    status, headers, body = request("POST", "/v1/kernal/heartbeat", {"uid": "x"})
    check("POST /v1/kernal/heartbeat", status == 200, status)

    uid = hashlib.sha256(b"11807385").hexdigest()
    status, headers, body = request("POST", "/v1/characters", {"uid": uid, "region": "US"})
    check("POST /v1/characters", status == 202, (status, body[:120]))
    if status == 202:
        request_id = json.loads(body)["requestId"]
        check("requestId 32", len(request_id) == 32 and all(c.isalnum() or c in "-_" for c in request_id), request_id)
        for attempt in range(3):
            status, headers, body = request(
                "GET", f"/v1/characters/{request_id}",
                headers={"Cookie": f"__Host-avatar_session=test"},
            )
            if status == 200:
                break
        check("GET poll", status == 200, (status, body[:120]))
        if status == 200:
            poll = json.loads(body)
            check("state ready", poll.get("state") == "ready", poll.get("state"))
            check("profile uid", poll.get("profile", {}).get("uid") == uid)
            model = poll.get("model", {})
            check("model url", model.get("url") == f"/v1/characters/{request_id}/model.glb", model.get("url"))
            check("model sha 64", len(model.get("sha256", "")) == 64)
            check("pieces", model.get("pieces") == 1)

            status, headers, body = request("GET", model["url"])
            check("GET model.glb", status == 200 and body[:4] == b"glTF", (status, body[:8]))
            check("model sha matches", hashlib.sha256(body).hexdigest() == model["sha256"])

    status, headers, body = request("GET", "/v1/art/HEAD/902000045")
    check("GET art", status == 200 and body[:8] == b"\x89PNG\r\n\x1a\n", (status, body[:8]))

    print("manifest")
    status, headers, body = request("GET", "/m/" + "A" * 43)
    check("GET manifest", status == 200 and b"software-package" in body, status)

    print()
    print("failures:", failures)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
