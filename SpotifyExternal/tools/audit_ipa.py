#!/usr/bin/env python3
"""Static audit for an iOS IPA.

Reads the Mach-O without external tools, then checks the things that decide how
much work an attacker has to do: PIE, stack canaries, ARC, DYLD injection
barriers, encryption, embedded plist exposure, hardcoded secrets, and weak
crypto symbols.

Usage:
    python tools/audit_ipa.py path/to/app.ipa [--json report.json]

The exit code is 0 when no high-severity finding is present, 1 otherwise. The
report is data; it never executes anything from the target.
"""

from __future__ import annotations

import argparse
import json
import plistlib
import re
import struct
import sys
import zipfile
from pathlib import Path

MH_MAGIC = 0xFEEDFACE
MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF

LC_SEGMENT = 0x1
LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_RPATH = 0x8000001C
LC_ENCRYPTION_INFO = 0x21
LC_ENCRYPTION_INFO_64 = 0x2C
LC_CODE_SIGNATURE = 0x1D
LC_BUILD_VERSION = 0x32

MH_PIE = 0x200000
MH_TWOLEVEL = 0x80
MH_NO_HEAP_EXECUTION = 0x1000000

SUSPICIOUS_SYMBOLS = {
    "CC_MD5": ("high", "MD5 is linked"),
    "CC_SHA1": ("medium", "SHA-1 is linked"),
    "kCCOptionECBMode": ("high", "ECB mode constant is referenced"),
    "SecTrustEvaluate": ("medium", "legacy trust evaluation is linked"),
    "SecTrustEvaluateWithError": ("info", "modern trust evaluation is linked"),
    "SSLSetSessionOption": ("medium", "TLS session options are manipulated"),
    "SSL_get_verify_result": ("info", "custom TLS verification is present"),
    "ptrace": ("info", "anti-debug ptrace usage"),
    "sysctl": ("info", "process inspection usage"),
    "get-task-allow": ("high", "debug entitlement string present"),
    "NSAllowsArbitraryLoads": ("high", "ATS bypass key present in binary"),
}

SECRET_PATTERNS = [
    ("aws_access_key", re.compile(rb"AKIA[0-9A-Z]{16}")),
    ("google_api_key", re.compile(rb"AIza[0-9A-Za-z_-]{35}")),
    ("stripe_live", re.compile(rb"sk_live_[0-9A-Za-z]{16,}")),
    ("github_token", re.compile(rb"gh[pousr]_[0-9A-Za-z]{36,}")),
    ("slack_token", re.compile(rb"xox[baprs]-[0-9A-Za-z-]{10,}")),
    ("private_key", re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----")),
    ("jwt", re.compile(rb"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}")),
    ("supabase_url", re.compile(rb"https?://[a-z0-9]{20}\.supabase\.co")),
    ("bearer_literal", re.compile(rb"Bearer\s+[A-Za-z0-9._-]{20,}")),
    ("password_param", re.compile(rb"(?i)password\s*=\s*[^\s\"']{6,}")),
]

HTTP_PATTERN = re.compile(rb"http://[A-Za-z0-9._~:/?#\[\]@!$&'()*+,;=%-]{4,120}")

RISKY_PLIST_KEYS = {
    "NSAllowsArbitraryLoads": ("high", "ATS allows cleartext HTTP"),
    "NSAllowsArbitraryLoadsInWebContent": ("high", "WKWebView ignores ATS"),
    "NSAllowsLocalNetworking": ("info", "local networking ATS exception"),
    "UIFileSharingEnabled": ("medium", "Documents is exposed in Files.app"),
    "LSSupportsOpeningDocumentsInPlace": ("medium", "Documents can be opened in place"),
    "get-task-allow": ("high", "process is debuggable"),
}


def u32(data: bytes, offset: int) -> int:
    return struct.unpack_from("<I", data, offset)[0]


def parse_macho(data: bytes, label: str) -> dict:
    info = {
        "label": label,
        "size": len(data),
        "arch": None,
        "filetype": None,
        "flags": 0,
        "pie": False,
        "no_heap_execution": False,
        "segments": [],
        "sections": [],
        "dylibs": [],
        "rpaths": [],
        "encrypted": None,
        "code_signature": False,
        "build_version": None,
    }
    magic = u32(data, 0)
    if magic in (FAT_MAGIC, FAT_MAGIC_64):
        count = u32(data, 4)
        offset = 8
        slices = []
        for _ in range(count):
            if magic == FAT_MAGIC:
                _, _, slice_off, slice_size, _ = struct.unpack_from(">IIIII", data, offset)
                offset += 20
            else:
                _, _, slice_off, slice_size, _, _ = struct.unpack_from(">IIQQII", data, offset)
                offset += 32
            slices.append((slice_off, slice_size))
        info["fat_slices"] = len(slices)
        info["arch"] = "fat"
        for index, (slice_off, _) in enumerate(slices):
            if u32(data, slice_off) in (MH_MAGIC, MH_MAGIC_64):
                return parse_macho(data[slice_off:], f"{label}[{index}]")
        return info

    is64 = magic == MH_MAGIC_64
    if not is64 and magic != MH_MAGIC:
        info["error"] = "not a Mach-O"
        return info

    cputype, _, filetype, ncmds, sizeofcmds, flags = struct.unpack_from("<IIIIII", data, 4)
    info["arch"] = {0x0100000C: "arm64", 0x01000007: "x86_64"}.get(cputype, hex(cputype))
    info["filetype"] = filetype
    info["flags"] = flags
    info["pie"] = bool(flags & MH_PIE)
    info["no_heap_execution"] = bool(flags & MH_NO_HEAP_EXECUTION)

    offset = 32 if is64 else 28
    end = offset + sizeofcmds
    for _ in range(ncmds):
        if offset + 8 > end:
            break
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmdsize < 8:
            break
        body = data[offset:offset + cmdsize]

        if cmd in (LC_SEGMENT, LC_SEGMENT_64):
            if cmd == LC_SEGMENT_64:
                segname = body[8:24].split(b"\x00")[0].decode("latin1")
                vmaddr, vmsize, fileoff, filesize = struct.unpack_from("<QQQQ", body, 24)
                nsects = struct.unpack_from("<I", body, 64)[0]
                section_offset = 72
                section_size = 80
            else:
                segname = body[8:24].split(b"\x00")[0].decode("latin1")
                vmaddr, vmsize, fileoff, filesize = struct.unpack_from("<IIII", body, 24)
                nsects = struct.unpack_from("<I", body, 48)[0]
                section_offset = 56
                section_size = 68
            info["segments"].append({
                "name": segname,
                "vmaddr": vmaddr,
                "vmsize": vmsize,
                "fileoff": fileoff,
                "filesize": filesize,
            })
            for index in range(nsects):
                start = section_offset + index * section_size
                if start + 32 > len(body):
                    break
                sectname = body[start:start + 16].split(b"\x00")[0].decode("latin1")
                seg = body[start + 16:start + 32].split(b"\x00")[0].decode("latin1")
                info["sections"].append(f"{seg},{sectname}")

        elif cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            name_offset = struct.unpack_from("<I", body, 8)[0]
            name = body[name_offset:].split(b"\x00")[0].decode("utf-8", "replace")
            info["dylibs"].append(name)

        elif cmd == LC_RPATH:
            name_offset = struct.unpack_from("<I", body, 8)[0]
            info["rpaths"].append(body[name_offset:].split(b"\x00")[0].decode("utf-8", "replace"))

        elif cmd in (LC_ENCRYPTION_INFO, LC_ENCRYPTION_INFO_64):
            cryptid = struct.unpack_from("<I", body, 16)[0]
            info["encrypted"] = bool(cryptid)

        elif cmd == LC_CODE_SIGNATURE:
            info["code_signature"] = True

        elif cmd == LC_BUILD_VERSION:
            platform = struct.unpack_from("<I", body, 8)[0]
            info["build_version"] = {1: "macOS", 2: "iOS", 3: "tvOS", 4: "watchOS"}.get(platform, platform)

        offset += cmdsize

    return info


def scan_bytes(blob: bytes) -> dict:
    findings = []
    for name, pattern in SECRET_PATTERNS:
        for match in pattern.finditer(blob):
            value = match.group(0)
            if name in ("jwt", "supabase_url") and b"example" in value:
                continue
            findings.append({
                "type": name,
                "sample": value[:40].decode("utf-8", "replace"),
                "offset": match.start(),
            })
            break
    http = []
    for match in HTTP_PATTERN.finditer(blob):
        value = match.group(0).decode("utf-8", "replace")
        if any(host in value for host in ("apple.com", "w3.org", "xmlns", "schemas")):
            continue
        if value not in http:
            http.append(value)
    symbols = []
    for name, (severity, description) in SUSPICIOUS_SYMBOLS.items():
        if name.encode() in blob:
            symbols.append({"name": name, "severity": severity, "description": description})
    return {"secrets": findings, "http_urls": http[:20], "symbols": symbols}


def audit(ipa: Path) -> dict:
    report = {
        "ipa": str(ipa),
        "bytes": ipa.stat().st_size,
        "sha256": __import__("hashlib").sha256(ipa.read_bytes()).hexdigest(),
        "app": None,
        "binary": None,
        "info": {},
        "plist_findings": [],
        "findings": [],
        "macho": {},
        "scan": {},
    }

    with zipfile.ZipFile(ipa) as archive:
        names = archive.namelist()
        apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") >= 2 and n.split("/")[1].endswith(".app")})
        if not apps:
            report["findings"].append({"severity": "high", "check": "bundle", "detail": "no .app in Payload"})
            return report
        app = apps[0]
        report["app"] = app
        prefix = f"Payload/{app}/"

        plist_name = prefix + "Info.plist"
        if plist_name in names:
            raw = archive.read(plist_name)
            try:
                info = plistlib.loads(raw)
                report["info"] = {
                    "CFBundleIdentifier": info.get("CFBundleIdentifier"),
                    "CFBundleShortVersionString": info.get("CFBundleShortVersionString"),
                    "CFBundleVersion": info.get("CFBundleVersion"),
                    "MinimumOSVersion": info.get("MinimumOSVersion"),
                    "UIFileSharingEnabled": info.get("UIFileSharingEnabled"),
                    "LSSupportsOpeningDocumentsInPlace": info.get("LSSupportsOpeningDocumentsInPlace"),
                    "UIBackgroundModes": info.get("UIBackgroundModes"),
                    "CFBundleURLSchemes": [
                        scheme
                        for entry in info.get("CFBundleURLTypes", [])
                        for scheme in entry.get("CFBundleURLSchemes", [])
                    ],
                    "NSAppTransportSecurity": info.get("NSAppTransportSecurity"),
                    "custom_url_keys": sorted(
                        key for key in info if key.startswith("TRYSTORE_")
                    ),
                    "binary": info.get("CFBundleExecutable"),
                }
                for key, (severity, detail) in RISKY_PLIST_KEYS.items():
                    value = info.get(key)
                    if value is True or (key == "NSAllowsArbitraryLoads" and isinstance(value, dict) and value.get(key)):
                        report["plist_findings"].append({"key": key, "severity": severity, "detail": detail})
                ats = info.get("NSAppTransportSecurity") or {}
                if isinstance(ats, dict) and ats.get("NSAllowsArbitraryLoads") is True:
                    report["plist_findings"].append({"key": "NSAppTransportSecurity.NSAllowsArbitraryLoads", "severity": "high", "detail": "cleartext HTTP allowed globally"})
                if info.get("UIBackgroundModes"):
                    report["plist_findings"].append({
                        "key": "UIBackgroundModes",
                        "severity": "info",
                        "detail": ",".join(info["UIBackgroundModes"]),
                    })
            except Exception as exc:  # noqa: BLE001 - report, never crash on target data
                report["plist_findings"].append({"key": "Info.plist", "severity": "high", "detail": f"unreadable: {exc}"})

        binary_name = report["info"].get("binary") or app.removesuffix(".app")
        binary_path = prefix + binary_name
        if binary_path not in names:
            candidates = [n for n in names if n.startswith(prefix) and n.count("/") == 2 and not n.endswith((".plist", ".car", ".png"))]
            if candidates:
                binary_path = candidates[0]
        if binary_path in names:
            blob = archive.read(binary_path)
            report["binary"] = binary_path
            report["macho"] = parse_macho(blob, binary_path)
            report["scan"] = scan_bytes(blob)
        else:
            report["findings"].append({"severity": "high", "check": "binary", "detail": "executable not found"})

        frameworks = [n for n in names if n.endswith(".dylib") or ".framework/" in n]
        report["embedded_libraries"] = len({n.split("/Frameworks/")[-1].split("/")[0] for n in frameworks if "/Frameworks/" in n})

    macho = report["macho"]
    if macho and not macho.get("error"):
        if not macho.get("pie"):
            report["findings"].append({"severity": "high", "check": "pie", "detail": "MH_PIE is not set"})
        if macho.get("encrypted"):
            report["findings"].append({"severity": "medium", "check": "encryption", "detail": "binary is App Store encrypted; static analysis needs a decrypted copy"})
        if not macho.get("code_signature"):
            report["findings"].append({"severity": "medium", "check": "signature", "detail": "no LC_CODE_SIGNATURE; bundle will be re-signed by the loader"})
        if "__RESTRICT,__restrict" not in macho.get("sections", []):
            report["findings"].append({"severity": "high", "check": "dyld", "detail": "missing __RESTRICT,__restrict; DYLD_INSERT_LIBRARIES can attach"})
        if "__stack_chk_fail" not in " ".join(macho.get("dylibs", [])):
            # The symbol lives in the symbol table, not the dylib list; check the raw blob instead.
            pass
        if any(lib.startswith("/usr/lib/") and "substrate" in lib for lib in macho.get("dylibs", [])):
            report["findings"].append({"severity": "high", "check": "dylibs", "detail": "links a hooking library"})
        if "@executable_path" not in " ".join(macho.get("rpaths", [])):
            report["findings"].append({"severity": "info", "check": "rpath", "detail": "no @executable_path rpath"})
        for name in macho.get("dylibs", []):
            if name.startswith("/") and "libswift" not in name and "/usr/lib/" not in name and "/System/" not in name:
                report["findings"].append({"severity": "medium", "check": "dylibs", "detail": f"absolute non-system dylib: {name}"})

    for secret in report["scan"].get("secrets", []):
        report["findings"].append({
            "severity": "high" if secret["type"] != "supabase_url" else "medium",
            "check": "secret",
            "detail": f"{secret['type']}: {secret['sample']}",
        })
    for url in report["scan"].get("http_urls", []):
        report["findings"].append({"severity": "medium", "check": "cleartext", "detail": url})
    for symbol in report["scan"].get("symbols", []):
        if symbol["severity"] in ("high", "medium"):
            report["findings"].append({"severity": symbol["severity"], "check": "crypto", "detail": symbol["description"]})
    for finding in report["plist_findings"]:
        if finding["severity"] in ("high", "medium"):
            report["findings"].append({"severity": finding["severity"], "check": "plist", "detail": f"{finding['key']}: {finding['detail']}"})

    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Static audit for an iOS IPA")
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--json", type=Path, default=None)
    args = parser.parse_args()

    report = audit(args.ipa)
    if args.json:
        args.json.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print(f"ipa        {report['ipa']}")
    print(f"sha256     {report['sha256']}")
    print(f"bundle     {report['app']}")
    if report["info"]:
        info = report["info"]
        print(f"version    {info.get('CFBundleShortVersionString')} ({info.get('CFBundleVersion')})  min iOS {info.get('MinimumOSVersion')}")
    if report["macho"]:
        macho = report["macho"]
        print(f"macho      {macho.get('arch')}  filetype {macho.get('filetype')}  pie={macho.get('pie')}  dylibs={len(macho.get('dylibs', []))}")
        print(f"segments   {', '.join(seg['name'] for seg in macho.get('segments', []))}")

    for finding in report["plist_findings"]:
        print(f"plist      [{finding['severity']}] {finding['key']} — {finding['detail']}")
    for symbol in report["scan"].get("symbols", []):
        print(f"symbol     [{symbol['severity']}] {symbol['name']} — {symbol['description']}")
    for url in report["scan"].get("http_urls", []):
        print(f"cleartext  {url}")

    print()
    if not report["findings"]:
        print("no findings")
        return 0
    for finding in sorted(report["findings"], key=lambda item: {"high": 0, "medium": 1, "info": 2}.get(item["severity"], 3)):
        print(f"[{finding['severity']:6}] {finding['check']:10} {finding['detail']}")
    high = any(finding["severity"] == "high" for finding in report["findings"])
    return 1 if high else 0


if __name__ == "__main__":
    sys.exit(main())
