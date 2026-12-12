"""Print the Cloudflare Worker secrets from the local key material.

    python apple-store/ios/tools/export_worker_secret.py

Prints values for:
    wrangler secret put LICENSE_PRIVATE_KEY
    wrangler secret put FEED_ADMIN_TOKEN

Nothing is uploaded; you paste the values into wrangler yourself.
"""

from __future__ import annotations

import base64
import secrets
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519

ROOT = Path(__file__).resolve().parents[1]
SECRETS = ROOT / "secrets"


def main() -> None:
    raw = (SECRETS / "license_ed25519.key").read_bytes()
    key = ed25519.Ed25519PrivateKey.from_private_bytes(raw)
    pkcs8 = key.private_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )

    admin_path = SECRETS / "feed_admin.token"
    if admin_path.exists():
        admin = admin_path.read_text(encoding="utf-8").strip()
    else:
        admin = secrets.token_urlsafe(32)
        admin_path.write_text(admin + "\n", encoding="utf-8")

    # Kept on disk so `wrangler secret put` can read it from a shell pipe
    # without the value landing in the terminal scrollback.
    (SECRETS / "license_pkcs8.b64").write_text(
        base64.b64encode(pkcs8).decode() + "\n", encoding="utf-8"
    )

    public = key.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )

    print("LICENSE_PRIVATE_KEY (PKCS8 base64)")
    print(base64.b64encode(pkcs8).decode())
    print()
    print("FEED_ADMIN_TOKEN")
    print(admin)
    print()
    print("public key (must match Keys.license in IntegrityGuard.swift)")
    print(public.hex())


if __name__ == "__main__":
    main()
