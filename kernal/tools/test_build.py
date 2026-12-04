#!/usr/bin/env python3
"""End-to-end build test for the KERNAL client58 IPA.

Runs the checks that can be executed off-device:

  * IPA structure, plists and bundled shader/asset resources
  * the patched Bile OS gate, emulated instruction by instruction
  * the live policy/ticket envelope against the exact KWF/KGR conditions
  * the worker route suite (kernal-api/test_worker.py)

    python kernal/tools/test_build.py \
        --ipa kernal/out/KERNAL_..._COMPAT_UNSIGNED.ipa

Exit code 0 only when every check passes.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import plistlib
import re
import struct
import subprocess
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec
from unicorn import Uc, UC_ARCH_ARM64, UC_MODE_ARM
from unicorn.arm64_const import UC_ARM64_REG_PC, UC_ARM64_REG_SP, UC_ARM64_REG_W0

BASE = "https://kernal-api.burgoajustin.workers.dev"
CREDENTIAL = "bgEYLMYFFjmeXLgLj0ecAVDbIXVn4_3rCZwG47HiDy4"
PUBLIC = "BFDVf_1IRzgT7YUX4f94TMVaERrCjdHoM-EsTygkeROozHqw1qW_HBTi7YkGtKRHjMr1duvszJ1C7azSw6Tobws"
EXPECTED_SHA256 = "fcbc9e9bf9278cfbfbd303b64e2fcbf5439a45d4966cccd928ccf703dd05b297"

GATE_OFFSET = 0x4CC4
GATE_BYTES = bytes.fromhex(
    "00008052e80340f91f6900f1e00000541f6d00f181010054e80740f91f0d00f1"
    "2801005407000014e80740f91f1d00f1a1000054e80b40f91f0d00f148000054"
    "20008052cfffff17"
)
ORIGINAL_GATE = bytes.fromhex(
    "00008052e80340f91f6d00f1a1fbff54e80740f91f0900f141fbff54200000d0"
    "00c82f91e1830091e2630091030080d2040080d2fc12009420faff35e82340b9"
    "e93342b84a8686524a28a6721f010a6b282686522807a0722001487ae0179f1a"
)
WEAPON_ROUTE = "Documents/contentcache/Optional/ios/gameassetbundles/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D"
NECK_ROUTE = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"
WEAPON_PREFIX = "Documents/contentcache/Optional/ios/gameassetbundles/shaders."
NECK_PREFIX = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer."
ROUTE_CHARS = re.compile(r"^[A-Za-z0-9_~=-]{1,160}$")
SHADER_BYTES = 1486274
ASSETINDEXER_BYTES = 46096


class Gate:
    def __init__(self) -> None:
        self.fail: list[str] = []
        self.ok: list[str] = []

    def check(self, condition: bool, label: str, detail: str = "") -> None:
        (self.ok if condition else self.fail).append(f"{label}{(': ' + detail) if detail else ''}")


def b64url(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def live_policy(base: str) -> dict:
    nonce = "ABCDEF01-2345-6789-ABCD-EF0123456789"
    body = json.dumps({"client": 5501743, "current_revision": 89, "nonce": nonce}).encode()
    request = urllib.request.Request(
        base.rstrip("/") + "/v1/policy",
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {CREDENTIAL}",
            "User-Agent": "Kernal-iOS-Keygen/2.0",
        },
        method="POST",
    )
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(request, timeout=40) as response:
        envelope = json.loads(response.read())
    key = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), b64url(PUBLIC))
    key.verify(b64url(envelope["signature"]), b64url(envelope["payload"]), ec.ECDSA(hashes.SHA256()))
    payload = json.loads(b64url(envelope["payload"]))
    return {"envelope": envelope, "payload": payload, "nonce": nonce}


def emulate_gate(stub: bytes, major: int, minor: int, patch: int) -> int:
    machine = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
    machine.mem_map(0x4000, 0x2000)
    machine.mem_write(GATE_OFFSET, stub)
    machine.mem_write(0x4C44, b"\xc0\x03\x5f\xd6")  # ret
    stack = 0x100000
    machine.mem_map(stack, 0x10000)
    sp = stack + 0x8000
    machine.mem_write(sp, struct.pack("<QQQ", major, minor, patch))
    machine.reg_write(UC_ARM64_REG_SP, sp)
    machine.reg_write(UC_ARM64_REG_PC, GATE_OFFSET)
    machine.emu_start(GATE_OFFSET, 0x4C44, count=64)
    return machine.reg_read(UC_ARM64_REG_W0)


def check_gate(gate: Gate, compat: bytes) -> None:
    actual = compat[GATE_OFFSET:GATE_OFFSET + len(GATE_BYTES)]
    gate.check(actual == GATE_BYTES, "gate bytes patched")
    gate.check(compat[GATE_OFFSET:GATE_OFFSET + len(ORIGINAL_GATE)] != ORIGINAL_GATE, "old 27.2-only gate gone")

    cases = [
        (26, 7, 0, 1, "26.7.0"),
        (26, 7, 3, 1, "26.7.3"),
        (26, 7, 4, 0, "26.7.4"),
        (26, 6, 1, 0, "26.6.1"),
        (25, 9, 9, 0, "25.9.9"),
        (27, 0, 0, 1, "27.0"),
        (27, 0, 1, 1, "27.0.1"),
        (27, 1, 2, 1, "27.1.2"),
        (27, 2, 1, 1, "27.2.1"),
        (27, 3, 0, 1, "27.3"),
        (27, 3, 9, 1, "27.3.9"),
        (27, 4, 0, 0, "27.4"),
        (28, 0, 0, 0, "28.0"),
    ]
    for major, minor, patch, expected, label in cases:
        got = emulate_gate(actual, major, minor, patch)
        gate.check(got == expected, f"gate {label}", f"w0={got} expected={expected}")


def check_resources(gate: Gate, files: dict[str, bytes]) -> None:
    weapons = plistlib.loads(files["Payload/Documentos.app/KernalWeapons.plist"])
    gate.check(weapons.get("schema") == 1, "weapons schema")
    options = {int(item["option"]): item for item in weapons.get("weapons", [])}
    gate.check(set(options) == {3, 4, 5, 6, 7}, "weapon options", str(sorted(options)))
    for option, item in sorted(options.items()):
        path = "Payload/Documentos.app/" + item["shader_path"]
        data = files.get(path)
        gate.check(data is not None, f"shader {option} present")
        if data is not None:
            gate.check(data[:7] == b"UnityFS", f"shader {option} UnityFS")
            gate.check(hashlib.sha256(data).hexdigest() == item["shader_sha256"], f"shader {option} sha256")

    original = "Payload/Documentos.app/Shaders/shader1/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D"
    gate.check(original in files and files[original][:7] == b"UnityFS", "shader 1 original")

    for zone in ("cabeza", "cuello", "pecho"):
        path = f"Payload/Documentos.app/CacheRes/{zone}/assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"
        gate.check(path in files and files[path][:7] == b"UnityFS", f"assetindexer {zone}")


def load_commands(data: bytes) -> list[tuple[int, int, int]]:
    count = struct.unpack_from("<I", data, 16)[0]
    offset = 32
    commands = []
    for _ in range(count):
        cmd, size = struct.unpack_from("<II", data, offset)
        commands.append((cmd, offset, size))
        offset += size
    return commands


def defined_symbols(data: bytes) -> set[str]:
    names: set[str] = set()
    for cmd, offset, _ in load_commands(data):
        if cmd != 0x2:
            continue
        symoff, nsyms, stroff, _ = struct.unpack_from("<IIII", data, offset + 8)
        for index in range(nsyms):
            strx, ntype, _, _, _ = struct.unpack_from("<IBBHQ", data, symoff + index * 16)
            if ntype & 0x0E == 0x0E and ntype & 0x01:
                end = data.index(b"\0", stroff + strx)
                names.add(data[stroff + strx:end].decode("utf-8", "replace"))
    return names


def loaded_dylibs(data: bytes) -> list[str]:
    names = []
    for cmd, offset, size in load_commands(data):
        if cmd not in (0xC, 0x80000018):
            continue
        nameoff = struct.unpack_from("<I", data, offset + 8)[0]
        names.append(data[offset + nameoff:offset + size].split(b"\0")[0].decode("utf-8", "replace"))
    return names


def symbol_value(data: bytes, wanted: str) -> int | None:
    for cmd, offset, _ in load_commands(data):
        if cmd != 0x2:
            continue
        symoff, nsyms, stroff, _ = struct.unpack_from("<IIII", data, offset + 8)
        for index in range(nsyms):
            strx, _, _, _, value = struct.unpack_from("<IBBHQ", data, symoff + index * 16)
            end = data.index(b"\0", stroff + strx)
            if data[stroff + strx:end].decode("utf-8", "replace") == wanted:
                return value
    return None


def segment_range(data: bytes, wanted: str) -> tuple[int, int] | None:
    for cmd, offset, _ in load_commands(data):
        if cmd != 0x19:
            continue
        name = data[offset + 8:offset + 24].split(b"\0")[0].decode("utf-8", "replace")
        if name != wanted:
            continue
        vmaddr, vmsize = struct.unpack_from("<QQ", data, offset + 24)
        return vmaddr, vmaddr + vmsize
    return None


def has_constructor(data: bytes) -> bool:
    for cmd, offset, _ in load_commands(data):
        if cmd != 0x19:
            continue
        nsects = struct.unpack_from("<I", data, offset + 64)[0]
        sect = offset + 72
        for _ in range(nsects):
            name = data[sect:sect + 16].rstrip(b"\0").decode("utf-8", "replace")
            size = struct.unpack_from("<Q", data, sect + 40)[0]
            if name in ("__mod_init_func", "__init_offsets") and size > 0:
                return True
            sect += 80
    return False


def check_binaries(gate: Gate, files: dict[str, bytes], app: str) -> None:
    filza = files[f"{app}/Filza"]
    libs = loaded_dylibs(filza)
    for required in (
        "@executable_path/Frameworks/KernalMenu.framework/KernalMenu",
        "@executable_path/Frameworks/libFFAssets.dylib",
        "@executable_path/Frameworks/KernalActivationGuard.framework/KernalActivationGuard",
    ):
        gate.check(required in libs, f"linked {required.rsplit('/', 1)[-1]}")

    menu = files[f"{app}/Frameworks/KernalMenu.framework/KernalMenu"]
    gate.check(b"@executable_path/Frameworks/KernalCompat.framework/KernalCompat" in menu, "menu loads bile bridge")
    gate.check(b"@executable_path/Frameworks/libKernalCompatUI.dylib" in menu, "menu loads compat UI")
    menu_exports = defined_symbols(menu)
    for symbol in (
        "_KernalConfiguredAssetRelativePath",
        "_KernalAssetSourceDecision71",
        "_KernalMappedAssetTarget71",
        "_KernalWeaponsEnabled",
        "_KernalAppUpdateAccessBlocked",
    ):
        gate.check(symbol in menu_exports, f"menu exports {symbol}")

    license_slot = symbol_value(menu, "_KCEnteredLicense")
    gate.check(license_slot == 0x90220, "license slot symbol", hex(license_slot or 0))
    data_segment = segment_range(menu, "__DATA")
    gate.check(
        data_segment is not None and data_segment[0] <= (license_slot or -1) < data_segment[1],
        "license slot inside __DATA",
    )

    compat = files[f"{app}/Frameworks/KernalCompat.framework/KernalCompat"]
    compat_exports = defined_symbols(compat)
    for symbol in (
        "_KCPrepare",
        "_KCStartVPNAndPrepare",
        "_KCAirliftRuntimeReady",
        "_KCCurrentContainerPath",
        "_KCReplaceFile",
        "_KCRestoreAll",
        "_KCSetLocalDevVPN",
    ):
        gate.check(symbol in compat_exports, f"bile exports {symbol}")

    dylib = files[f"{app}/Frameworks/libKernalCompatUI.dylib"]
    gate.check(has_constructor(dylib), "compat UI constructor")
    gate.check(b"https://t.me/JvztxnXchannel" in dylib, "compat UI telegram channel")
    gate.check(b"AVAudioSessionCategoryPlayback" in dylib, "compat UI background audio")
    gate.check(b"com.kernal.ios.license" in dylib, "compat UI license seed")
    gate.check(b"KERNAL_DEVICE_ID" in dylib, "compat UI device id seed")
    gate.check(b"_dyld_get_image_header" in dylib, "compat UI dyld header")
    gate.check(b"_dyld_get_image_vmaddr_slide" not in dylib, "compat UI no double slide")
    gate.check(b"__DATA" in dylib, "compat UI segment bounds")

    weapons = plistlib.loads(files[f"{app}/KernalWeapons.plist"])
    for item in weapons.get("weapons", []):
        gate.check(item["shader_sha256"].encode() in menu, f"menu hash {item['option']}")
        data = files[f"{app}/{item['shader_path']}"]
        gate.check(len(data) == SHADER_BYTES, f"shader {item['option']} size", str(len(data)))

    original = files[f"{app}/Shaders/shader1/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D"]
    gate.check(len(original) == SHADER_BYTES, "shader 1 size", str(len(original)))

    for zone in ("cabeza", "cuello", "pecho"):
        data = files[f"{app}/CacheRes/{zone}/assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"]
        gate.check(len(data) == ASSETINDEXER_BYTES, f"assetindexer {zone} size", str(len(data)))

    hashes = {
        hashlib.sha256(files[f"{app}/CacheRes/{zone}/assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"]).hexdigest()
        for zone in ("cabeza", "cuello", "pecho")
    }
    gate.check(len(hashes) == 3, "assetindexer zones differ")


def check_plists(gate: Gate, files: dict[str, bytes]) -> None:
    info = plistlib.loads(files["Payload/Documentos.app/Info.plist"])
    gate.check(info.get("CFBundleIdentifier") == "com.apple.mobile.MobileHouseArrest", "bundle identifier")
    gate.check(info.get("CFBundleExecutable") == "Filza", "bundle executable")
    gate.check("audio" in (info.get("UIBackgroundModes") or []), "background audio mode")

    update = plistlib.loads(files["Payload/Documentos.app/KernalUpdate.plist"])
    gate.check(update.get("client") == 5501743, "update client")
    gate.check(update.get("revision") == 89, "update revision")
    gate.check(update.get("bundleIdentifier") == "com.apple.mobile.MobileHouseArrest", "update bundle")
    gate.check(re.fullmatch(r"[0-9a-f]{64}", update.get("recipientBinding", "")) is not None, "update recipient binding")

    target = plistlib.loads(files["Payload/Documentos.app/KernalBileTarget.plist"])
    gate.check(target.get("client") == 5501743, "bile target client")
    gate.check(target.get("targetBundle") in ("com.dts.freefireth", "com.dts.freefiremax"), "bile target bundle")
    gate.check(target.get("initialBackendStoresWereEmpty") is True, "bile empty stores")
    gate.check(re.fullmatch(r"[0-9a-f]{64}", target.get("baselineAppdataSHA256", "")) is not None, "bile baseline sha")
    gate.check(re.fullmatch(
        r"/private/var/mobile/Containers/Data/Application/[A-Fa-f0-9-]{36}",
        target.get("targetContainer", ""),
    ) is not None, "bile target container")


def check_policy(gate: Gate, expected_sha: str, base: str) -> None:
    result = live_policy(base)
    envelope, payload = result["envelope"], result["payload"]
    gate.check(envelope.get("signature_algorithm") == "ECDSA_P256_SHA256_DER", "policy signature algorithm")
    gate.check(payload.get("schema") == 1, "policy schema 1")
    gate.check(payload.get("kind") == "policy", "policy kind")
    gate.check(payload.get("bundle_id") == "com.apple.mobile.MobileHouseArrest", "policy bundle")
    gate.check(payload.get("client") == 5501743, "policy client")
    gate.check(payload.get("current_revision") == 89, "policy revision")
    gate.check(payload.get("mandatory") is False, "policy not mandatory")
    gate.check(payload.get("request_nonce") == result["nonce"], "policy nonce echo")
    gate.check(isinstance(payload.get("policy_seq"), int), "policy_seq int")
    gate.check(isinstance(payload.get("issued_at"), int) and abs(time.time() - payload["issued_at"]) <= 300, "issued_at fresh")
    gate.check(re.fullmatch(r"[a-zA-Z0-9-]{1,64}", payload.get("release_id", "")) is not None, "release_id")
    gate.check(payload.get("sha256") == expected_sha, "policy release sha256", payload.get("sha256", ""))

    controls = payload.get("feature_controls", {})
    gate.check(controls.get("schema") == 1, "feature schema")
    gate.check(isinstance(controls.get("generation"), int) and 1 <= controls["generation"] <= 1000000000, "feature generation")
    gate.check(controls.get("weapons_enabled") is True, "weapons enabled")
    gate.check(controls.get("lease_seconds") == 300, "lease 300")

    routes = payload.get("global_routes", {})
    gate.check(set(routes) == {"version", "updated_at", "weapon_path", "neck_path"}, "routes keys")
    gate.check(isinstance(routes.get("version"), int) and 0 <= routes["version"] <= 1000000000, "routes version")
    gate.check(isinstance(routes.get("updated_at"), int) and 0 <= routes["updated_at"] <= 7258118400, "routes updated_at")
    weapon, neck = routes.get("weapon_path", ""), routes.get("neck_path", "")
    gate.check(weapon == WEAPON_ROUTE, "weapon path", weapon)
    gate.check(neck == NECK_ROUTE, "neck path", neck)
    gate.check(weapon.startswith(WEAPON_PREFIX) and ROUTE_CHARS.fullmatch(weapon[len(WEAPON_PREFIX):]) is not None, "weapon path shape")
    gate.check(neck.startswith(NECK_PREFIX) and ROUTE_CHARS.fullmatch(neck[len(NECK_PREFIX):]) is not None, "neck path shape")


def check_worker(gate: Gate) -> None:
    script = Path(__file__).resolve().parents[2] / "kernal-api" / "test_worker.py"
    result = subprocess.run([sys.executable, str(script)], capture_output=True, text=True)
    tail = (result.stdout + result.stderr).strip().splitlines()[-1:] or ["no output"]
    gate.check(result.returncode == 0 and "failures: 0" in result.stdout, "worker route suite", tail[0])


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipa", default=str(Path(__file__).resolve().parents[2] /
        "kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_COMPAT_UNSIGNED.ipa"))
    parser.add_argument("--base", default=BASE)
    parser.add_argument("--expected-sha256", default=EXPECTED_SHA256)
    parser.add_argument("--skip-live", action="store_true")
    args = parser.parse_args(argv)

    ipa = Path(args.ipa)
    gate = Gate()
    gate.check(ipa.exists(), "ipa present", str(ipa))
    if not ipa.exists():
        print("\n".join(gate.fail))
        return 1

    with zipfile.ZipFile(ipa) as archive:
        gate.check(archive.testzip() is None, "zip integrity")
        names = archive.namelist()
        gate.check(len(names) == len(set(names)), "no duplicate entries")
        files = {name: archive.read(name) for name in names if not name.endswith("/")}

    apps = sorted({name.split("/")[1] for name in files if name.startswith("Payload/") and name.count("/") > 1})
    gate.check(apps == ["Documentos.app"], "single app", ",".join(apps))
    app = "Payload/Documentos.app"

    gate.check(f"{app}/Frameworks/KernalMenu.framework/KernalMenu" in files, "KernalMenu present")
    gate.check(f"{app}/Frameworks/libFFAssets.dylib" in files, "libFFAssets present")
    gate.check(f"{app}/Frameworks/KernalCompat.framework/KernalCompat" in files, "KernalCompat present")
    gate.check(f"{app}/Frameworks/libKernalCompatUI.dylib" in files, "compat UI present")
    gate.check(not any("/_CodeSignature/" in name for name in names), "no stale signatures")

    machos = [name for name, data in files.items()
              if len(data) >= 8 and struct.unpack_from("<I", data, 0)[0] == 0xFEEDFACF]
    gate.check(len(machos) >= 70, "mach-o inventory", str(len(machos)))

    check_plists(gate, files)
    check_resources(gate, files)
    check_binaries(gate, files, app)
    check_gate(gate, files[f"{app}/Frameworks/KernalCompat.framework/KernalCompat"])

    menu = files[f"{app}/Frameworks/KernalMenu.framework/KernalMenu"]
    gate.check(b"com.kernal.ios.lease.v1." in menu, "menu lease marker")
    gate.check(b"Kernal-iOS-Keygen" not in menu, "menu no keygen payload")
    gate.check(b"KernalAppUpdateAccessBlocked" in menu, "menu policy gate symbol")

    dylib = files[f"{app}/Frameworks/libKernalCompatUI.dylib"]
    gate.check(b"ffc_mwwu1r2u_lar6c71ybmkf040kukcb" in dylib, "dylib license key")
    gate.check(b"KernalMenu" in dylib, "dylib menu lookup")
    gate.check(b"com.kernal.ios.license" in dylib, "dylib fingerprint seed")

    if not args.skip_live:
        try:
            check_policy(gate, args.expected_sha256, args.base)
            check_worker(gate)
        except Exception as error:  # noqa: BLE001 - report the network failure as a test failure
            gate.check(False, "live worker", str(error))

    print(f"ipa      {ipa}")
    print(f"sha256   {hashlib.sha256(ipa.read_bytes()).hexdigest()}")
    for line in gate.ok:
        print(f"  ok   {line}")
    for line in gate.fail:
        print(f"  FAIL {line}")
    print(f"\n{len(gate.ok)} passed, {len(gate.fail)} failed")
    return 1 if gate.fail else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
