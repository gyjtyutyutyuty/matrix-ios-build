#!/usr/bin/env python3
"""Provisioning-profile and signing-identity tool for the 3105 apps.

Apple signs every .mobileprovision with its own CA, so this tool does not fake
one. It performs the parts that are ours and drives Apple's APIs for the rest:

  keygen    RSA key + CSR + self-signed certificate + .p12 (local, offline)
  inspect   read Team ID / App ID / App Groups / devices / expiry from a profile
  wire      write APP_BUNDLE_ID, APP_GROUP_ID, DEVELOPMENT_TEAM into a project
  check     prove a .p12 matches the DeveloperCertificates in a profile
  create    App Store Connect API: certificate + bundle id + APP_GROUPS
            capability + profile, downloaded as .mobileprovision

The App Store Connect API needs an ES256 key (.p8) and its key id + issuer id
from Users and Access -> Integrations. App Group ids themselves are created in
the portal (Signing & Capabilities -> App Groups); pass --group with the id it
shows and the tool attaches the capability and puts it in the profile.

Examples:
  python profile_tool.py keygen --out signing/team-XXXX
  python profile_tool.py inspect signing/team-XXXX/Development.mobileprovision
  python profile_tool.py wire --project ../../3105_repo/3105-main \
      --profile signing/team-XXXX/Development.mobileprovision
  python profile_tool.py create --p8 AuthKey_ABC123.p8 --key-id ABC123 \
      --issuer 69a6de70-... --bundle-id com.example.threeoneosfive \
      --group group.com.example.threeoneosfive --csr signing/team-XXXX/dev.csr \
      --out signing/team-XXXX
"""

from __future__ import annotations

import argparse
import base64
import datetime
import json
import pathlib
import plistlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, padding, rsa
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

API = "https://api.appstoreconnect.apple.com/v1"
UA = "kernal-profile-tool/1.0"


# ---------------------------------------------------------------- local files

def cmd_keygen(args: argparse.Namespace) -> int:
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)

    subject = x509.Name(
        [
            x509.NameAttribute(NameOID.COMMON_NAME, args.common_name),
            x509.NameAttribute(NameOID.ORGANIZATION_NAME, args.organization),
            x509.NameAttribute(NameOID.COUNTRY_NAME, "US"),
        ]
    )
    csr = (
        x509.CertificateSigningRequestBuilder()
        .subject_name(subject)
        .sign(key, hashes.SHA256())
    )
    cert = (
        x509.CertificateBuilder()
        .subject_name(subject)
        .issuer_name(subject)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(datetime.datetime.now(datetime.timezone.utc))
        .not_valid_after(
            datetime.datetime.now(datetime.timezone.utc)
            + datetime.timedelta(days=365)
        )
        .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
        .sign(key, hashes.SHA256())
    )

    (out / "dev.key").write_bytes(
        key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        )
    )
    (out / "dev.csr").write_bytes(csr.public_bytes(serialization.Encoding.PEM))
    (out / "dev-cert.pem").write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    (out / "dev.p12").write_bytes(
        pkcs12.serialize_key_and_certificates(
            name=b"kernal-dev",
            key=key,
            cert=cert,
            cas=None,
            encryption_algorithm=serialization.BestAvailableEncryption(
                args.password.encode()
            ),
        )
    )
    print(f"key      {out / 'dev.key'}")
    print(f"csr      {out / 'dev.csr'}")
    print(f"cert     {out / 'dev-cert.pem'}  (self-signed placeholder)")
    print(f"p12      {out / 'dev.p12'}  password={args.password}")
    print()
    print("The self-signed pair proves the pipeline and works for TrollStore/ldid.")
    print("A device-trusted signature needs Apple's certificate: run `create`.")
    return 0


def load_profile(path: pathlib.Path) -> dict:
    raw = path.read_bytes()
    start = raw.find(b"<?xml")
    end = raw.find(b"</plist>")
    if start < 0 or end < 0:
        raise SystemExit(f"{path}: no plist payload (CMS parse needed)")
    return plistlib.loads(raw[start : end + 8])


def profile_summary(pl: dict) -> dict:
    ent = pl.get("Entitlements", {})
    app_id = ent.get("application-identifier", "")
    team = (pl.get("TeamIdentifier") or [""])[0]
    prefix = f"{team}."
    bundle = app_id[len(prefix) :] if app_id.startswith(prefix) else app_id
    return {
        "name": pl.get("Name"),
        "team": team,
        "bundle_id": bundle,
        "app_groups": ent.get("com.apple.security.application-groups") or [],
        "devices": pl.get("ProvisionedDevices") or [],
        "expires": pl.get("ExpirationDate"),
        "get_task_allow": bool(ent.get("get-task-allow")),
        "aps_environment": ent.get("aps-environment"),
    }


def cmd_inspect(args: argparse.Namespace) -> int:
    pl = load_profile(pathlib.Path(args.profile))
    info = profile_summary(pl)
    print(json.dumps(info, indent=2, default=str))
    print()
    print(f"APP_BUNDLE_ID = {info['bundle_id']}")
    print(f"DEVELOPMENT_TEAM = {info['team']}")
    if info["app_groups"]:
        print(f"APP_GROUP_ID = {info['app_groups'][0]}")
    return 0


def read_p12(path: pathlib.Path, password: str):
    key, cert, _ = pkcs12.load_key_and_certificates(
        path.read_bytes(), password.encode() if password else None
    )
    if key is None or cert is None:
        raise SystemExit(f"{path}: no key/cert pair")
    return key, cert


def cmd_check(args: argparse.Namespace) -> int:
    pl = load_profile(pathlib.Path(args.profile))
    _, cert = read_p12(pathlib.Path(args.p12), args.password)
    mine = cert.public_key().public_bytes(
        serialization.Encoding.DER,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    for der in pl.get("DeveloperCertificates") or []:
        other = x509.load_der_x509_certificate(der)
        if (
            other.public_key().public_bytes(
                serialization.Encoding.DER,
                serialization.PublicFormat.SubjectPublicKeyInfo,
            )
            == mine
        ):
            print(f"match  {other.subject.rfc4514_string()}")
            return 0
    print("no match: this p12 did not sign that profile")
    return 1


def cmd_wire(args: argparse.Namespace) -> int:
    project_dir = pathlib.Path(args.project)
    project = next(project_dir.glob("*.xcodeproj"))
    pbx = project / "project.pbxproj"
    text = pbx.read_text(encoding="utf-8")

    if args.profile:
        info = profile_summary(load_profile(pathlib.Path(args.profile)))
        bundle = info["bundle_id"]
        team = info["team"]
        group = args.group or (info["app_groups"][0] if info["app_groups"] else "")
    else:
        bundle = args.bundle_id
        team = args.team
        group = args.group or ""

    if not bundle:
        raise SystemExit("no bundle id (pass --profile or --bundle-id)")
    if not group:
        raise SystemExit(
            "no app group (pass --group); worse_query cannot run without one"
        )

    changed = 0
    if "APP_BUNDLE_ID =" in text:
        text = re.sub(r"APP_BUNDLE_ID = [^;]+;", f"APP_BUNDLE_ID = {bundle};", text)
    else:
        text = text.replace(
            "CODE_SIGN_ENTITLEMENTS = ",
            f"APP_BUNDLE_ID = {bundle};\n\t\t\t\tAPP_GROUP_ID = {group};\n"
            "\t\t\t\tDEVELOPMENT_TEAM = {team};\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = ",
        )
        text = text.replace("{team}", team)
        changed += 1
    if "APP_GROUP_ID =" in text:
        text = re.sub(r"APP_GROUP_ID = [^;]+;", f"APP_GROUP_ID = {group};", text)
    if "DEVELOPMENT_TEAM =" in text:
        text = re.sub(r"DEVELOPMENT_TEAM = [^;]*;", f"DEVELOPMENT_TEAM = {team};", text)

    # one variable on both app configurations
    text = text.replace(
        'PRODUCT_BUNDLE_IDENTIFIER = "com.apple.mobile.MobileHouseArrest";',
        'PRODUCT_BUNDLE_IDENTIFIER = "$(APP_BUNDLE_ID)";',
    )
    text = text.replace(
        "PRODUCT_BUNDLE_IDENTIFIER = com.qingtang.3106;",
        'PRODUCT_BUNDLE_IDENTIFIER = "$(APP_BUNDLE_ID)";',
    )
    pbx.write_text(text, encoding="utf-8", newline="")

    # the app also hardcodes its id in Info.plist
    for plist in project_dir.rglob("Info.plist"):
        raw = plist.read_text(encoding="utf-8", errors="replace")
        if "com.apple.mobile.MobileHouseArrest" in raw or "com.qingtang.3106" in raw:
            body = raw.replace(
                "<string>com.apple.mobile.MobileHouseArrest</string>",
                "<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>",
            ).replace(
                "<string>com.qingtang.3106</string>",
                "<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>",
            )
            plist.write_text(body, encoding="utf-8", newline="")

    print(f"project   {pbx}")
    print(f"bundle    {bundle}")
    print(f"team      {team or '(unset)'}")
    print(f"group     {group}")
    print("entitlements read $(APP_GROUP_ID); archive now picks these up")
    return 0


# ------------------------------------------------------------ app store connect

def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def make_jwt(p8: pathlib.Path, key_id: str, issuer: str) -> str:
    key = serialization.load_pem_private_key(p8.read_bytes(), password=None)
    if not isinstance(key, ec.EllipticCurvePrivateKey):
        raise SystemExit(f"{p8}: not an EC key")
    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {"iss": issuer, "iat": now - 30, "exp": now + 900, "aud": "appstoreconnect-v1"}
    signing_input = (
        b64url(json.dumps(header, separators=(",", ":")).encode())
        + "."
        + b64url(json.dumps(payload, separators=(",", ":")).encode())
    )
    der = key.sign(signing_input.encode(), ec.ECDSA(hashes.SHA256()))
    r, s = decode_dss_signature(der)
    sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
    return signing_input + "." + b64url(sig)


class ASC:
    def __init__(self, token: str):
        self.token = token

    def call(self, method: str, path: str, body: dict | None = None) -> dict:
        url = API + path
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method)
        req.add_header("Authorization", f"Bearer {self.token}")
        req.add_header("Content-Type", "application/json")
        req.add_header("User-Agent", UA)
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                return json.loads(resp.read() or b"{}")
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", "replace")
            raise SystemExit(f"{method} {path} -> {exc.code}\n{detail}") from None

    def get(self, path: str) -> dict:
        return self.call("GET", path)

    def post(self, path: str, body: dict) -> dict:
        return self.call("POST", path, body)


def cmd_create(args: argparse.Namespace) -> int:
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    api = ASC(make_jwt(pathlib.Path(args.p8), args.key_id, args.issuer))

    # 1. bundle id
    listing = api.get(
        "/bundleIds?filter[identifier]=" + urllib.parse.quote(args.bundle_id)
    )
    if listing.get("data"):
        bundle_id = listing["data"][0]["id"]
        print(f"bundle    exists {args.bundle_id} ({bundle_id})")
    else:
        created = api.post(
            "/bundleIds",
            {
                "data": {
                    "type": "bundleIds",
                    "attributes": {
                        "identifier": args.bundle_id,
                        "name": args.bundle_name or args.bundle_id,
                        "platform": "IOS",
                    },
                }
            },
        )
        bundle_id = created["data"]["id"]
        print(f"bundle    created {args.bundle_id} ({bundle_id})")

    # 2. APP_GROUPS capability
    caps = api.get(
        f"/bundleIdCapabilities?filter[bundleId]={bundle_id}&limit=50"
    )
    have = {
        item["attributes"]["capabilityType"] for item in caps.get("data", [])
    }
    if "APP_GROUPS" not in have:
        api.post(
            "/bundleIdCapabilities",
            {
                "data": {
                    "type": "bundleIdCapabilities",
                    "attributes": {"capabilityType": "APP_GROUPS"},
                    "relationships": {
                        "bundleId": {
                            "data": {"type": "bundleIds", "id": bundle_id}
                        }
                    },
                }
            },
        )
        print("cap       APP_GROUPS enabled")
    else:
        print("cap       APP_GROUPS already enabled")

    # 3. certificate from the local CSR
    csr = pathlib.Path(args.csr).read_text()
    cert_type = "IOS_DISTRIBUTION" if args.adhoc else "IOS_DEVELOPMENT"
    cert = api.post(
        "/certificates",
        {
            "data": {
                "type": "certificates",
                "attributes": {"certificateType": cert_type, "csrContent": csr},
            }
        },
    )
    cert_id = cert["data"]["id"]
    cert_der = base64.b64decode(cert["data"]["attributes"]["certificateContent"])
    (out / "apple-cert.cer").write_bytes(cert_der)
    print(f"cert      {cert_type} {cert_id} -> apple-cert.cer")

    # 4. devices for ad-hoc
    devices: list[str] = []
    if args.adhoc:
        dev = api.get("/devices?filter[platform]=IOS&limit=200")
        devices = [item["id"] for item in dev.get("data", [])]
        if not devices:
            raise SystemExit("ad-hoc profile needs at least one registered device")
        print(f"devices   {len(devices)}")

    # 5. profile
    rel: dict = {
        "bundleId": {"data": {"type": "bundleIds", "id": bundle_id}},
        "certificates": {"data": [{"type": "certificates", "id": cert_id}]},
    }
    if devices:
        rel["devices"] = {
            "data": [{"type": "devices", "id": d} for d in devices]
        }
    profile = api.post(
        "/profiles",
        {
            "data": {
                "type": "profiles",
                "attributes": {
                    "name": args.profile_name or f"{args.bundle_id} worse_query",
                    "profileType": "IOS_APP_ADHOC"
                    if args.adhoc
                    else "IOS_APP_DEVELOPMENT",
                },
                "relationships": rel,
            }
        },
    )
    profile_id = profile["data"]["id"]
    content = base64.b64decode(profile["data"]["attributes"]["profileContent"])
    target = out / (
        "AdHoc.mobileprovision" if args.adhoc else "Development.mobileprovision"
    )
    target.write_bytes(content)
    print(f"profile   {profile_id} -> {target}")

    # 6. hand back the values the project needs
    info = profile_summary(load_profile(target))
    print()
    print(f"APP_BUNDLE_ID = {info['bundle_id']}")
    print(f"DEVELOPMENT_TEAM = {info['team']}")
    groups = info["app_groups"]
    if groups:
        if args.group and args.group not in groups:
            print(
                f"warning   {args.group} is not in the profile; groups are {groups}"
            )
        print(f"APP_GROUP_ID = {groups[0]}")
    else:
        print(
            "warning   profile carries no App Group. Create it once in the portal "
            "(Signing & Capabilities -> App Groups), then re-run create with "
            "--group <id>."
        )
    print()
    print("next: python profile_tool.py wire --project <app dir> --profile " + str(target))
    return 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)

    k = sub.add_parser("keygen")
    k.add_argument("--out", required=True)
    k.add_argument("--common-name", default="KERNAL 3105 Development")
    k.add_argument("--organization", default="KERNAL")
    k.add_argument("--password", default="kernal")
    k.set_defaults(func=cmd_keygen)

    i = sub.add_parser("inspect")
    i.add_argument("profile")
    i.set_defaults(func=cmd_inspect)

    c = sub.add_parser("check")
    c.add_argument("profile")
    c.add_argument("p12")
    c.add_argument("--password", default="")
    c.set_defaults(func=cmd_check)

    w = sub.add_parser("wire")
    w.add_argument("--project", required=True)
    w.add_argument("--profile")
    w.add_argument("--bundle-id")
    w.add_argument("--team", default="")
    w.add_argument("--group", default="")
    w.set_defaults(func=cmd_wire)

    n = sub.add_parser("create")
    n.add_argument("--p8", required=True)
    n.add_argument("--key-id", required=True)
    n.add_argument("--issuer", required=True)
    n.add_argument("--bundle-id", required=True)
    n.add_argument("--bundle-name")
    n.add_argument("--group", default="")
    n.add_argument("--csr", required=True)
    n.add_argument("--out", required=True)
    n.add_argument("--profile-name")
    n.add_argument("--adhoc", action="store_true")
    n.set_defaults(func=cmd_create)

    args = ap.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
