#!/usr/bin/env python3
"""Point every KERNAL control-plane URL at the live backend.

The client58 menu has the vendor host compiled into C strings that carry paths
(`https://host/v1/assets/download`, `/v1/security/report`, `/v1/batches`) and
into bare host literals. `KernalUpdate.plist` carries the same origin plus the
signing identity. This tool rewrites both to the backend in `kernal-api/`.

Each occurrence is rewritten as a whole C string (prefix, host, suffix) and
NUL-padded inside the original string length, so no Mach-O offset moves and no
path is truncated. Signing is left to `inject_compat_ui.py`.

    python kernal/tools/connect_apis.py \
        --ipa kernal/out/KERNAL_..._LIVEAPI_UNSIGNED.ipa \
        --origin https://kernal-api.burgoajustin.workers.dev \
        --credential <43 chars> \
        --signing-key-id <64 hex> \
        --signing-public-key <87 b64url> \
        --out out/KERNAL_APIS.ipa
"""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import plistlib
import sys
import zipfile

MENU = "Frameworks/KernalMenu.framework/KernalMenu"
PLIST = "KernalUpdate.plist"

VENDOR_HOSTS = [
    b"kernal-app-updates.breiner14ramirez.workers.dev",
    b"kernal-diagnostics.breiner14ramirez.workers.dev",
]


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def rewrite_host(data: bytes, old_host: bytes, new_host: bytes) -> tuple[bytes, list[dict]]:
    """Rewrite every C string that contains `old_host`, preserving its suffix."""
    out = bytearray(data)
    report: list[dict] = []
    cursor = 0
    while True:
        index = out.find(old_host, cursor)
        if index < 0:
            break
        start = out.rfind(b"\x00", 0, index) + 1
        end = out.find(b"\x00", index)
        if end < 0:
            raise SystemExit("unterminated C string")
        original = bytes(out[start:end])
        replacement = original.replace(old_host, new_host)
        if len(replacement) > len(original):
            raise SystemExit(f"replacement longer than original: {original!r}")
        out[start:end] = replacement + b"\x00" * (len(original) - len(replacement))
        report.append(
            {
                "offset": start,
                "before": original.decode("utf-8", "replace"),
                "after": replacement.decode("utf-8", "replace"),
                "original_length": len(original),
                "new_length": len(replacement),
            }
        )
        cursor = end
    if not report:
        raise SystemExit(f"literal not found: {old_host.decode()}")
    return bytes(out), report


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--config", default="kernal/build/config.client58.json")
    ap.add_argument("--origin", default=None)
    ap.add_argument("--credential", default=None)
    ap.add_argument("--signing-key-id", default=None)
    ap.add_argument("--signing-public-key", default=None)
    args = ap.parse_args(argv)

    if args.config and pathlib.Path(args.config).exists():
        cfg = json.loads(pathlib.Path(args.config).read_text(encoding="utf-8"))
        args.origin = args.origin or cfg.get("origin")
        args.credential = args.credential or cfg.get("credential")
        args.signing_key_id = args.signing_key_id or cfg.get("signing_key_id")
        args.signing_public_key = args.signing_public_key or cfg.get("signing_public_key")
    missing = [
        name
        for name, value in (
            ("origin", args.origin),
            ("credential", args.credential),
            ("signing-key-id", args.signing_key_id),
            ("signing-public-key", args.signing_public_key),
        )
        if not value
    ]
    if missing:
        raise SystemExit(f"missing values: {', '.join(missing)} (pass flags or --config)")


    origin = args.origin.rstrip("/")
    origin_bytes = origin.encode()
    host_bytes = origin.split("://", 1)[1].encode()

    ipa = pathlib.Path(args.ipa)
    with zipfile.ZipFile(ipa) as z:
        names = z.namelist()
        apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2})
        apps = [a for a in apps if a.endswith(".app")]
        if len(apps) != 1:
            raise SystemExit(f"expected one app, found {apps}")
        app = apps[0]
        menu_member = f"Payload/{app}/{MENU}"
        plist_member = f"Payload/{app}/{PLIST}"
        if menu_member not in names or plist_member not in names:
            raise SystemExit("menu or KernalUpdate.plist missing")

        menu = z.read(menu_member)
        patched_menu = menu
        literals: list[dict] = []
        for vendor in VENDOR_HOSTS:
            patched_menu, report = rewrite_host(patched_menu, vendor, host_bytes)
            literals.extend(report)
        if len(patched_menu) != len(menu):
            raise SystemExit("menu size changed")

        raw_plist = z.read(plist_member)
        fmt = plistlib.FMT_BINARY if raw_plist[:6] == b"bplist" else plistlib.FMT_XML
        plist = plistlib.loads(raw_plist)
        before = {
            "origin": plist.get("origin"),
            "credential": plist.get("credential"),
            "signingKeyID": plist.get("signingKeyID"),
            "signingPublicKey": plist.get("signingPublicKey"),
        }
        plist["origin"] = origin
        plist["credential"] = args.credential
        plist["signingKeyID"] = args.signing_key_id
        plist["signingPublicKey"] = args.signing_public_key
        patched_plist = plistlib.dumps(plist, fmt=fmt, sort_keys=False)

        out = pathlib.Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        if out.exists():
            out.unlink()

        written = 0
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as dst:
            for info in z.infolist():
                if info.filename in ("Payload/", f"Payload/{app}/"):
                    continue
                if "/_CodeSignature/" in info.filename:
                    continue
                if info.filename == menu_member:
                    payload = patched_menu
                elif info.filename == plist_member:
                    payload = patched_plist
                else:
                    payload = z.read(info.filename)
                zi = zipfile.ZipInfo(info.filename, date_time=(2026, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                mode = 0o755 if (info.external_attr >> 16) & 0o111 else 0o644
                zi.external_attr = (0o100000 | mode) << 16
                dst.writestr(zi, payload)
                written += 1

    with zipfile.ZipFile(out) as check:
        check_menu = check.read(menu_member)
        check_plist = plistlib.loads(check.read(plist_member))
        for vendor in VENDOR_HOSTS:
            if vendor in check_menu:
                raise SystemExit(f"verification failed: {vendor!r} still present")
        required = [
            origin_bytes + b"/v1/assets/download",
            origin_bytes + b"/v1/security/report",
            origin_bytes + b"/v1/batches",
            origin_bytes,
        ]
        for literal in required:
            if literal not in check_menu:
                raise SystemExit(f"verification failed: {literal!r} absent")
        # Every rewritten string must still be its full new value followed by NUL.
        def has_exact_string(data: bytes, literal: bytes) -> bool:
            cursor = 0
            while True:
                index = data.find(literal, cursor)
                if index < 0:
                    return False
                if data[index + len(literal) : index + len(literal) + 1] == b"\x00":
                    return True
                cursor = index + 1

        for literal in required:
            if not has_exact_string(check_menu, literal):
                raise SystemExit(f"verification failed: {literal!r} truncated")
        if check_plist.get("origin") != origin:
            raise SystemExit("verification failed: plist origin")
        if check_plist.get("credential") != args.credential:
            raise SystemExit("verification failed: plist credential")
        if check_plist.get("signingKeyID") != args.signing_key_id:
            raise SystemExit("verification failed: plist signingKeyID")
        if check_plist.get("signingPublicKey") != args.signing_public_key:
            raise SystemExit("verification failed: plist signingPublicKey")

    receipt = {
        "ipa": str(ipa),
        "ipa_sha256": sha256(ipa.read_bytes()),
        "out": str(out),
        "out_sha256": sha256(out.read_bytes()),
        "bytes": out.stat().st_size,
        "app": app,
        "origin": origin,
        "menu_sha256_before": sha256(menu),
        "menu_sha256_after": sha256(patched_menu),
        "menu_literals": literals,
        "plist_before": before,
        "plist_after": {
            "origin": origin,
            "credential": args.credential,
            "signingKeyID": args.signing_key_id,
            "signingPublicKey": args.signing_public_key,
        },
        "entries": written,
    }
    out.with_suffix(".connect.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
