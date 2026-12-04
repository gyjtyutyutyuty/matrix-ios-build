#!/usr/bin/env python3
"""Build gate for a KERNAL client IPA.

Checks structure, plists, Mach-O inventory and the integration markers that
prove the keygen bridge and the lease are actually present in the payload.

Usage:
    python kernal/tools/verify_ipa.py <ipa> [--config kernal/build/config.client58.json]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import struct
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from macho import FILE_TYPES, MH_MAGIC, MH_MAGIC_64, parse  # noqa: E402

MARKERS = {
    "keygen": [b"Kernal-iOS-Keygen/2.0", b"KERNAL_LICENSE_ROUTE_V1_", b"com.kernal.ios.license"],
    "lease": [b"com.kernal.ios.lease.v1.", b"KLSLogin"],
    "bile": [b"BileEscape", b"worse_query"],
}

# patch_bile_gate.py rewrites _KBBAllowed so the MCM bridge accepts the
# whole declared matrix (26.7.x and 27.0-27.3.x) instead of only 27.2/24B119.
BILE_GATE_OFFSET = 0x4CC4
BILE_GATE = bytes.fromhex(
    "00008052e80340f91f6900f1e00000541f6d00f181010054e80740f91f0d00f1"
    "2801005407000014e80740f91f1d00f1a1000054e80b40f91f0d00f148000054"
    "20008052cfffff17"
)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


class Gate:
    def __init__(self) -> None:
        self.fail: list[str] = []
        self.warn: list[str] = []
        self.ok: list[str] = []

    def check(self, cond: bool, label: str, detail: str = "") -> None:
        (self.ok if cond else self.fail).append(f"{label}{(': ' + detail) if detail else ''}")

    def note(self, cond: bool, label: str, detail: str = "") -> None:
        if not cond:
            self.warn.append(f"{label}{(': ' + detail) if detail else ''}")


def collect_machos(files: dict[str, bytes]) -> dict[str, object]:
    out = {}
    for name, data in files.items():
        if len(data) < 8:
            continue
        if struct.unpack_from("<I", data, 0)[0] in (MH_MAGIC, MH_MAGIC_64):
            try:
                out[name] = parse(Path(name), 0, len(data), data)
            except Exception:  # noqa: BLE001 - a broken macho is itself a finding
                out[name] = "unparsable"
    return out


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("ipa")
    ap.add_argument("--config")
    args = ap.parse_args(argv[1:])

    ipa = Path(args.ipa)
    g = Gate()
    g.check(ipa.exists(), "ipa present", str(ipa))
    if not ipa.exists():
        return 1

    cfg = json.loads(Path(args.config).read_text(encoding="utf-8")) if args.config else None

    with zipfile.ZipFile(ipa) as z:
        bad = z.testzip()
        g.check(bad is None, "zip integrity", bad or "clean")
        names = z.namelist()
        g.check(len(names) == len(set(names)), "no duplicate entries")
        files = {n: z.read(n) for n in names if not n.endswith("/")}

    apps = sorted({n.split("/")[1] for n in files if n.startswith("Payload/") and n.count("/") > 1})
    g.check(len(apps) == 1, "single .app", ",".join(apps))
    if len(apps) != 1:
        return 1
    app = f"Payload/{apps[0]}"

    signed_dirs = [n for n in names if "/_CodeSignature/" in n]
    if cfg and cfg.get("keep_signatures"):
        g.note(True, "signatures kept")
    else:
        g.check(not signed_dirs, "no stale code signatures", f"{len(signed_dirs)} left")

    machos = collect_machos(files)
    g.check(len(machos) > 50, "mach-o inventory", f"{len(machos)} binaries")

    menu_name = f"{app}/Frameworks/KernalMenu.framework/KernalMenu"
    dylib_name = f"{app}/Frameworks/libFFAssets.dylib"
    g.check(menu_name in files, "KernalMenu present")
    g.check(dylib_name in files, "libFFAssets present")

    if menu_name in files:
        menu = files[menu_name]
        g.check(b"com.kernal.ios.lease.v1." in menu, "lease marker in menu")
        g.check(b"KLSLogin" in menu or b"KLSRestore" in menu, "lease hooks compiled in")
        g.check(b"Kernal-iOS-Keygen" not in menu, "menu carries no keygen payload")

    if dylib_name in files:
        dylib = files[dylib_name]
        g.check(dylib.count(b"api.keygen.sh") == 12, "keygen account routes", str(dylib.count(b"api.keygen.sh")))
        g.check(b"KERNAL_LICENSE_ROUTE_V1_" in dylib, "route key prefix present")
        g.check(b"com.kernal.ios.license" in dylib, "device fingerprint keychain item")
        g.check(b"com.kernal.ios.lease.v1." not in dylib, "dylib carries no lease store")

    compat_name = f"{app}/Frameworks/KernalCompat.framework/KernalCompat"
    if compat_name in files:
        compat = files[compat_name]
        gate = compat[BILE_GATE_OFFSET:BILE_GATE_OFFSET + len(BILE_GATE)]
        g.check(gate == BILE_GATE, "bile gate covers iOS 26.7-27.3")
    else:
        g.fail.append("KernalCompat.framework missing")

    update_path = f"{app}/KernalUpdate.plist"
    general_path = f"{app}/KernalGeneral.plist"
    if update_path in files:
        u = plistlib.loads(files[update_path])
        if cfg:
            g.check(u.get("client") == cfg["client"], "update.client", str(u.get("client")))
            g.check(u.get("revision") == cfg["revision"], "update.revision", str(u.get("revision")))
            g.check(u.get("appVariant") == cfg["app_variant"], "update.variant", str(u.get("appVariant")))
            g.check(u.get("origin") == cfg["origin"], "update.origin", str(u.get("origin")))
        g.check(bool(u.get("recipientBinding")), "recipient binding set")
    else:
        g.fail.append("KernalUpdate.plist missing")

    if general_path in files:
        gp = plistlib.loads(files[general_path])
        if cfg:
            g.check(gp.get("revision") == cfg["revision"], "general.revision", str(gp.get("revision")))
    else:
        g.fail.append("KernalGeneral.plist missing")

    menu_info_path = f"{app}/Frameworks/KernalMenu.framework/Info.plist"
    if menu_info_path in files:
        mi = plistlib.loads(files[menu_info_path])
        if cfg and cfg.get("menu_info_version"):
            g.check(mi.get("CFBundleVersion") == cfg["menu_info_version"], "menu CFBundleVersion", str(mi.get("CFBundleVersion")))

    total = sum(len(v) for v in files.values())
    print(f"ipa     {ipa}")
    print(f"sha256  {sha256(ipa.read_bytes())}")
    print(f"app     {app}")
    print(f"entries {len(files)}  bytes {total}")
    print(f"machos  {len(machos)}")
    archs = {}
    for name, m in machos.items():
        if isinstance(m, str):
            continue
        archs[m.arch] = archs.get(m.arch, 0) + 1
    print(f"arches  {archs}")

    for line in g.ok:
        print(f"  ok   {line}")
    for line in g.warn:
        print(f"  warn {line}")
    for line in g.fail:
        print(f"  FAIL {line}")

    print(f"\n{len(g.ok)} passed, {len(g.warn)} warnings, {len(g.fail)} failed")
    return 1 if g.fail else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
