#!/usr/bin/env python3
"""Generate the P-256 signing identity the KERNAL client validates.

The client checks the policy/ticket envelope against `signingPublicKey`
(87 b64url chars = 65 uncompressed bytes) and `signingKeyID` (64 hex).
This prints the plist values and the private JWK the worker signs with.

    python kernal-api/gen_keys.py [--out kernal-api/keys.json]
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import pathlib
import secrets
import string
import sys

from cryptography.hazmat.primitives.asymmetric import ec

ALPHABET = string.ascii_letters + string.digits + "_-"


def b64url(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode()


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", default="kernal-api/keys.json")
    args = ap.parse_args(argv)

    key = ec.generate_private_key(ec.SECP256R1())
    numbers = key.private_numbers()
    public = numbers.public_numbers

    def int_to_bytes(value: int, size: int = 32) -> bytes:
        return value.to_bytes(size, "big")

    raw = b"\x04" + int_to_bytes(public.x) + int_to_bytes(public.y)
    public_b64 = b64url(raw)
    kid = hashlib.sha256(raw).hexdigest()

    private_jwk = {
        "kty": "EC",
        "crv": "P-256",
        "x": b64url(int_to_bytes(public.x)),
        "y": b64url(int_to_bytes(public.y)),
        "d": b64url(int_to_bytes(numbers.private_value)),
        "key_ops": ["sign"],
        "ext": True,
    }

    credential = "".join(secrets.choice(ALPHABET) for _ in range(43))

    payload = {
        "public_key_b64url": public_b64,
        "signing_key_id": kid,
        "credential": credential,
        "private_jwk": private_jwk,
    }
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    print("public_key_b64url:", public_b64, f"({len(public_b64)} chars)")
    print("signing_key_id:  ", kid, f"({len(kid)} chars)")
    print("credential:      ", credential, f"({len(credential)} chars)")
    print("private jwk:     ", json.dumps(private_jwk, separators=(",", ":")))
    print("wrote", out)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
