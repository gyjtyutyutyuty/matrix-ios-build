#!/usr/bin/env python3
"""Export the character API / UID / clothing / settings stack as one zip.

The bundle pulls together the four layers that produce a character in the
client58 build:

  * iOS runtime: the WKWebView bridge, GLB installer, profile card, clothing
    slots, Player ID editor and settings/PIN flow.
  * automation backend: the ffhub server/worker that turns a UID into an
    assembled clothing GLB.
  * control plane: the Cloudflare worker the app calls for policy, session,
    characters, model and art.
  * reference assets: the packaged clothing sheet, character art, original
    model and the model the live worker serves.

    python kernal/tools/export_character_stack.py \
        --out out/KERNAL_CHARACTER_API_UID_CLOTHING_SETTINGS.zip
"""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
PREFIX = "KERNAL-CHARACTER-API-UID-CLOTHING-SETTINGS"
IPA = ROOT / "kernal/out/KERNAL_CLIENT58_BILE_27545.89.18_NOKEY_NOINTEGRITY_LIVEAPI_COMPAT_UNSIGNED.ipa"
DEFAULT_OUT = ROOT / "out" / "KERNAL_CHARACTER_API_UID_CLOTHING_SETTINGS.zip"

IOS = [
    ("KernalCharacter-r28.m", "kernal/src/candidate-native/KernalCharacter-r28.m"),
    ("KernalGLB-r28.m", "kernal/src/candidate-native/KernalGLB-r28.m"),
    ("KernalRemoteAssetsR80.m", "kernal/src/candidate-native/KernalRemoteAssetsR80.m"),
    ("KernalDefaults-r28.m", "kernal/src/candidate-native/KernalDefaults-r28.m"),
    ("KernalHistoryStoreR28.m", "kernal/src/candidate-native/KernalHistoryStoreR28.m"),
    ("KernalRanks.m", "kernal/src/candidate-native/KernalRanks.m"),
    ("KernalRememberR20.m", "kernal/src/candidate-native/KernalRememberR20.m"),
    ("KernalPlayerEditorR53.m", "kernal/src/candidate-native/KernalPlayerEditorR53.m"),
    ("KernalLoadingR19.m", "kernal/src/candidate-native/KernalLoadingR19.m"),
    ("KernalDiagnostics.m", "kernal/src/candidate-native/KernalDiagnostics.m"),
    ("KernalPrivacyR68.m", "kernal/src/candidate-native/KernalPrivacyR68.m"),
    ("KernalMenuIOS27R68.m", "kernal/src/candidate-native/KernalMenuIOS27R68.m"),
]

AUTOMATION = [
    ("ffhub/server.py", "ffhub-3d/ffhub/server.py"),
    ("ffhub/worker.py", "ffhub-3d/ffhub/worker.py"),
    ("ffhub/assembler.py", "ffhub-3d/ffhub/assembler.py"),
    ("ffhub/catalog.py", "ffhub-3d/ffhub/catalog.py"),
    ("ffhub/catalog_build.py", "ffhub-3d/ffhub/catalog_build.py"),
    ("ffhub/checks.py", "ffhub-3d/ffhub/checks.py"),
    ("ffhub/colors.py", "ffhub-3d/ffhub/colors.py"),
    ("ffhub/config.py", "ffhub-3d/ffhub/config.py"),
    ("ffhub/demo.py", "ffhub-3d/ffhub/demo.py"),
    ("ffhub/flock.py", "ffhub-3d/ffhub/flock.py"),
    ("ffhub/glb.py", "ffhub-3d/ffhub/glb.py"),
    ("ffhub/glb_import.py", "ffhub-3d/ffhub/glb_import.py"),
    ("ffhub/imagecache.py", "ffhub-3d/ffhub/imagecache.py"),
    ("ffhub/models.py", "ffhub-3d/ffhub/models.py"),
    ("ffhub/primitives.py", "ffhub-3d/ffhub/primitives.py"),
    ("ffhub/provider.py", "ffhub-3d/ffhub/provider.py"),
    ("ffhub/queue.py", "ffhub-3d/ffhub/queue.py"),
    ("ffhub/reuse.py", "ffhub-3d/ffhub/reuse.py"),
    ("ffhub/texture.py", "ffhub-3d/ffhub/texture.py"),
    ("ffhub/validation.py", "ffhub-3d/ffhub/validation.py"),
    ("ffhub/__init__.py", "ffhub-3d/ffhub/__init__.py"),
    ("ffhub/panel/index.html", "ffhub-3d/ffhub/panel/index.html"),
    ("ffhub/systemd/ffhub-backend.service", "ffhub-3d/ffhub/systemd/ffhub-backend.service"),
    ("ffhub/systemd/ffhub-worker.service", "ffhub-3d/ffhub/systemd/ffhub-worker.service"),
    ("tools/add_item.py", "ffhub-3d/tools/add_item.py"),
    ("tools/make_gray.py", "ffhub-3d/tools/make_gray.py"),
    ("run.sh", "ffhub-3d/run.sh"),
    ("run.ps1", "ffhub-3d/run.ps1"),
    ("stop.ps1", "ffhub-3d/stop.ps1"),
    ("verify_live.py", "ffhub-3d/verify_live.py"),
    ("README.md", "ffhub-3d/README.md"),
    ("WORK_SUMMARY.md", "ffhub-3d/WORK_SUMMARY.md"),
]

SETTINGS = [
    ("settings/ffhub.env.example", "ffhub-3d/ffhub.env.example"),
    ("settings/catalog_map.example.json", "ffhub-3d/catalog_map.example.json"),
]

WORKER = [
    ("kernal-worker/worker.js", "kernal-api/worker.js"),
    ("kernal-worker/test_worker.py", "kernal-api/test_worker.py"),
    ("kernal-worker/wrangler.toml", "kernal-api/wrangler.toml"),
    ("kernal-worker/keys.json", "kernal-api/keys.json"),
    ("kernal-worker/README.md", "kernal-api/README.md"),
    ("tools/connect_apis.py", "kernal/tools/connect_apis.py"),
    ("tools/patch_player_key.py", "kernal/tools/patch_player_key.py"),
]

FFAPI = [
    ("ffapi/README.md", "ffapi-server/README.md"),
    ("ffapi/run.cmd", "ffapi-server/run.cmd"),
    ("ffapi/ffapi/aes.py", "ffapi-server/ffapi/aes.py"),
    ("ffapi/ffapi/client.py", "ffapi-server/ffapi/client.py"),
    ("ffapi/ffapi/game.py", "ffapi-server/ffapi/game.py"),
    ("ffapi/ffapi/httpx.py", "ffapi-server/ffapi/httpx.py"),
    ("ffapi/ffapi/pb.py", "ffapi-server/ffapi/pb.py"),
    ("ffapi/ffapi/profile.py", "ffapi-server/ffapi/profile.py"),
    ("ffapi/ffapi/relay.py", "ffapi-server/ffapi/relay.py"),
    ("ffapi/ffapi/server.py", "ffapi-server/ffapi/server.py"),
    ("ffapi/ffapi/weapons.py", "ffapi-server/ffapi/weapons.py"),
    ("ffapi/ffapi/__init__.py", "ffapi-server/ffapi/__init__.py"),
    ("ffapi/ffapi/__main__.py", "ffapi-server/ffapi/__main__.py"),
    ("ffapi/data/weapons.json", "ffapi-server/data/weapons.json"),
    ("ffapi/tests/smoke.py", "ffapi-server/tests/smoke.py"),
]

CLOTHING_DIRS = [
    ("catalog", "ffhub-3d/catalog"),
    ("glb", "ffhub-3d/data/glb"),
]

ASSETS = [
    ("assets/DefaultClothing.png", "Payload/Documentos.app/Frameworks/KernalMenu.framework/DefaultClothing.png"),
    ("assets/character_hd.png", "Payload/Documentos.app/character_hd.png"),
    ("assets/sakura_model.obj", "Payload/Documentos.app/sakura_model.obj"),
    ("assets/sakura_model.mtl", "Payload/Documentos.app/sakura_model.mtl"),
    ("assets/model.glb", "ffhub-3d/data/glb/live_11807385.glb"),
]

ENDPOINTS = {
    "generated_from": "client58 fcbc9e9b + ffhub-3d",
    "origins": {
        "kernal_control": "https://kernal-api.burgoajustin.workers.dev",
        "avatar": "https://avatar-studio-private-pc.breiner14ramirez.workers.dev/",
        "player": "https://developers.freefirecommunity.com/api/v1",
        "ffhub_local": "http://127.0.0.1:8891",
        "ffapi_local": "http://127.0.0.1:8000",
    },
    "groups": {
        "character_automation": [
            {
                "method": "GET",
                "path": "/api/profile?uid={uid}",
                "auth": "FFHUB_PANEL_TOKEN when set",
                "response": "profile + equipped clothes ids + avatar_id",
                "caller": "ffhub/server.py -> provider.fetch_profile",
            },
            {
                "method": "GET",
                "path": "/api/thumb?itemID={id}",
                "auth": "FFHUB_PANEL_TOKEN when set",
                "response": "PNG item image",
                "caller": "ffhub/server.py -> provider.fetch_item_image",
            },
            {
                "method": "POST",
                "path": "/api/generate",
                "body": {"uid": "string"},
                "response": {"job_id": "string", "state": "En cola"},
                "caller": "ffhub/server.py -> queue.enqueue",
            },
            {
                "method": "GET",
                "path": "/api/status?job_id={id}",
                "response": {"state": "En cola|Generando|Listo|Parcial|Error"},
                "caller": "ffhub/server.py -> queue.status",
            },
            {
                "method": "GET",
                "path": "/api/glb?job_id={id}",
                "response": "model/gltf-binary",
                "caller": "ffhub/server.py -> queue.artifact",
            },
        ],
        "character_client": [
            {
                "method": "POST",
                "path": "/v1/kernal/session",
                "auth": "none",
                "response": "Set-Cookie __Host-avatar_session",
                "caller": "KernalCharacter-r28.m KCHandleLogin",
            },
            {
                "method": "POST",
                "path": "/v1/kernal/heartbeat",
                "response": {"ok": True, "refresh_after": 30},
                "caller": "KernalCharacter-r28.m presence loop",
            },
            {
                "method": "POST",
                "path": "/v1/characters",
                "body": {"uid": "string", "region": "string"},
                "response": {"requestId": "32 chars"},
                "caller": "avatar worker, polled by the WKWebView",
            },
            {
                "method": "GET",
                "path": "/v1/characters/{requestId}",
                "response": {"state": "ready", "profile": {}, "model": {"url": "", "sha256": "", "pieces": 1}},
                "caller": "WKWebView fetch monkey-patch",
            },
            {
                "method": "GET",
                "path": "/v1/characters/{requestId}/model.glb",
                "response": "model/gltf-binary",
                "caller": "KernalCharacter-r28.m acceptReadyForUID",
            },
            {
                "method": "GET",
                "path": "/v1/art/{uid}/{item}",
                "response": "image/png",
                "caller": "KernalCharacter-r28.m loadClothing",
            },
        ],
        "player_uid": [
            {
                "method": "GET",
                "path": "/info?region={region}&uid={uid}",
                "auth": "x-api-key",
                "response": {"basicInfo": {"accountId": "", "nickname": "", "region": ""}, "profileInfo": {"clothes": [], "avatarId": ""}},
                "caller": "ffhub/provider.py fetch_profile",
            },
            {
                "method": "GET",
                "path": "/image?itemID={id}",
                "auth": "x-api-key",
                "response": "image/png",
                "caller": "ffhub/provider.py fetch_item_image",
            },
            {
                "method": "GET",
                "path": "/v1/player/{uid}",
                "auth": "local ffapi (direct game relay)",
                "response": {"uid": "", "profile": {}, "fields": {}},
                "caller": "ffapi/server.py",
            },
            {
                "method": "GET",
                "path": "/v1/player/{uid}/stats?mode=career",
                "auth": "local ffapi",
                "response": "player statistics",
                "caller": "ffapi/server.py",
            },
            {
                "method": "GET",
                "path": "/v1/weapons",
                "auth": "local ffapi",
                "response": "weapon catalog",
                "caller": "ffapi/server.py",
            },
            {
                "method": "GET",
                "path": "/stats?uid={uid}",
                "auth": "x-api-key",
                "response": "player statistics",
                "caller": "client58 player window",
            },
            {
                "method": "GET",
                "path": "/bancheck?lang=es&uid={uid}",
                "auth": "x-api-key",
                "response": "ban state",
                "caller": "client58 player window",
            },
            {
                "method": "GET",
                "path": "/stats",
                "auth": "x-api-key",
                "response": "aggregate stats",
                "caller": "client58 player window",
            },
        ],
        "clothing": [
            {
                "method": "GET",
                "path": "/api/thumb?itemID={id}",
                "response": "PNG",
                "caller": "panel and ffhub provider",
            },
            {
                "method": "GET",
                "path": "/v1/art/{uid}/{item}",
                "response": "PNG",
                "caller": "KernalCharacter-r28.m",
            },
        ],
        "settings": [
            {
                "method": "POST",
                "path": "/v1/policy",
                "auth": "Bearer credential",
                "body": {"client": 5501743, "current_revision": 89, "nonce": "uuid"},
                "response": "signed envelope: feature_controls, global_routes, policy_seq",
                "caller": "KernalMandatoryUpdateR52.m",
            },
            {
                "method": "POST",
                "path": "/v1/ticket",
                "auth": "Bearer credential",
                "body": {"client": 5501743, "nonce": "uuid"},
                "response": "signed envelope: nonce, sha256, expires_at",
                "caller": "client58 activation",
            },
            {
                "method": "POST",
                "path": "/v1/assets/download",
                "auth": "Bearer credential",
                "response": "release manifest / asset",
                "caller": "client58 update",
            },
            {
                "method": "POST",
                "path": "/v1/security/report",
                "response": {"ok": True},
                "caller": "KernalMandatoryUpdateR52.m security reporter",
            },
            {
                "method": "POST",
                "path": "/v1/batches",
                "response": {"ok": True},
                "caller": "KernalDiagnostics.m",
            },
        ],
    },
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def add_file(target: zipfile.ZipFile, name: str, data: bytes, manifest: list[dict]) -> None:
    entry = zipfile.ZipInfo(f"{PREFIX}/{name}", date_time=(2026, 1, 1, 0, 0, 0))
    entry.compress_type = zipfile.ZIP_DEFLATED
    entry.external_attr = (0o100000 | 0o644) << 16
    target.writestr(entry, data)
    manifest.append({"path": name, "bytes": len(data), "sha256": sha256(data)})


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--ipa", default=str(IPA))
    args = parser.parse_args(argv)

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()

    manifest: list[dict] = []
    missing: list[str] = []

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as target:
        for name, relative in IOS:
            path = ROOT / relative
            if not path.exists():
                missing.append(relative)
                continue
            add_file(target, f"ios/{name}", path.read_bytes(), manifest)

        for name, relative in AUTOMATION:
            path = ROOT / relative
            if not path.exists():
                missing.append(relative)
                continue
            add_file(target, f"automation/{name}", path.read_bytes(), manifest)

        for name, relative in WORKER:
            path = ROOT / relative
            if not path.exists():
                missing.append(relative)
                continue
            add_file(target, f"api/{name}", path.read_bytes(), manifest)

        for name, relative in SETTINGS:
            path = ROOT / relative
            if not path.exists():
                missing.append(relative)
                continue
            add_file(target, name, path.read_bytes(), manifest)

        for name, relative in FFAPI:
            path = ROOT / relative
            if not path.exists():
                missing.append(relative)
                continue
            add_file(target, f"api/{name}", path.read_bytes(), manifest)

        for name, relative in CLOTHING_DIRS:
            directory = ROOT / relative
            if not directory.is_dir():
                missing.append(relative)
                continue
            for path in sorted(directory.rglob("*")):
                if not path.is_file() or "__pycache__" in path.parts:
                    continue
                add_file(target, f"clothing/{name}/{path.relative_to(directory).as_posix()}",
                         path.read_bytes(), manifest)

        with zipfile.ZipFile(args.ipa) as ipa:
            for name, member in ASSETS:
                if member.startswith("Payload/"):
                    if member not in ipa.namelist():
                        missing.append(member)
                        continue
                    data = ipa.read(member)
                else:
                    path = ROOT / member
                    if not path.exists():
                        missing.append(member)
                        continue
                    data = path.read_bytes()
                add_file(target, name, data, manifest)

        add_file(target, "api/endpoints.json",
                 json.dumps(ENDPOINTS, indent=2).encode() + b"\n", manifest)

        readme = f"""# KERNAL character stack

Extracted from `{ROOT.as_posix()}` on 2026-12-04.

## Layout

- `ios/` — the client58 runtime: WKWebView bridge, GLB installer, profile
  card, clothing slots, Player ID editor, settings/PIN flow, diagnostics.
- `automation/` — ffhub: UID -> profile -> clothing assembly -> GLB.
  `server.py` exposes `/api/profile`, `/api/thumb`, `/api/generate`,
  `/api/status`, `/api/glb`; `worker.py` runs the queue.
- `api/kernal-worker/` — the Cloudflare worker the app calls: policy,
  ticket, session, heartbeat, characters, model, art, diagnostics.
- `api/ffapi/` — the direct player/UID API: `/v1/player/{{uid}}`,
  `/v1/player/{{uid}}/stats`, `/v1/weapons`.
- `api/endpoints.json` — every endpoint, origin, auth, body, response and
  the client module that calls it.
- `clothing/` — the automatic-dressing catalog (manifest, meshes, textures)
  and the assembled GLBs, including the model the live worker serves.
- `assets/` — `DefaultClothing.png`, `character_hd.png`, the original
  `sakura_model.obj/.mtl` and `model.glb`.
- `settings/` — example `ffhub.env` and `catalog_map.example.json` (the real
  `ffhub.env` is not included; it holds the provider key).

## Run the automation backend

```
cd automation
cp ../settings/ffhub.env.example ffhub.env    # fill FREE_FIRE_API_KEY
python -m ffhub.server
python -m ffhub.worker                        # second terminal
```

Panel: `http://127.0.0.1:8891/`.

## Deploy the control plane

```
cd api/kernal-worker
npx wrangler deploy --config wrangler.toml
```

`worker.js` carries the release sha, the P-256 signing key and the KV
binding. `test_worker.py` exercises every route.

## Client flow

1. `KernalPlayerEditorR53.m` stores the Player ID.
2. `KernalCharacter-r28.m` opens the avatar session, waits for the login
   text, then lets the WKWebView call `/v1/characters`.
3. The poll returns `profile` + `model`; `KernalGLB-r28.m` installs the
   SceneKit node and `KernalCharacter` loads clothing from `/v1/art/`.
4. `KernalDefaults-r28.m` renders the profile card and the default
   clothing preview.
5. `KernalPrivacyR68.m` owns the PIN/settings flow.

## Manifest

`MANIFEST.json` lists every file with its sha256 and byte size.
"""
        add_file(target, "README.md", readme.encode(), manifest)
        add_file(target, "MANIFEST.json",
                 json.dumps({"prefix": PREFIX, "files": manifest}, indent=2).encode() + b"\n",
                 [])

    with zipfile.ZipFile(out) as check:
        if check.testzip() is not None:
            raise SystemExit("zip integrity failed")

    print(json.dumps({
        "out": str(out),
        "bytes": out.stat().st_size,
        "sha256": sha256(out.read_bytes()),
        "entries": len(manifest) + 1,
        "missing": missing,
    }, indent=2))
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
