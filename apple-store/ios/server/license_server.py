"""NEXIUM license server.

Issues Ed25519-signed license tokens, binds keys to devices, proxies the Free
Fire upstream so the API key never ships in the app, and exposes two decoy
routes that look like the real API.

    python apple-store/ios/server/license_server.py --host 0.0.0.0 --port 8787
    python apple-store/ios/server/license_server.py --cert fullchain.pem --key priv.pem

Real routes (HMAC-signed, device-bound):
    POST /api/v2/license      activate | verify | renew | release
    GET  /api/v2/player       uid, region
    GET  /api/v2/banner       uid, region   (302 to the upstream PNG)
    POST /api/v2/attest       telemetry only

Curtain routes (plain, always plausible, never useful):
    GET  /api/v1/status
    POST /api/v1/license
    GET  /api/v1/player

The app's pinned verification key is the license public key below. Tokens
from the curtain are signed by a throwaway key generated at boot, so a client
built against the decoys cannot validate anything.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import ssl
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ed25519
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

ROOT = Path(__file__).resolve().parents[1]
SECRETS = ROOT / "secrets"
CACHE = Path(__file__).resolve().parent / ".cache"
REGISTRY = CACHE / "licenses.json"
DECOY_LOG = CACHE / "decoy_hits.log"
ATTEST_LOG = CACHE / "attest.log"
NONCE_WINDOW = 600
CLOCK_SKEW = 300
MAX_FAILURES = 12
FAILURE_WINDOW = 900

UPSTREAM = os.environ.get("NEXIUM_UPSTREAM", "https://siambhau69.eu.cc").rstrip("/")
UPSTREAM_KEY = os.environ.get("NEXIUM_UPSTREAM_KEY", "").strip()
CHROME_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
)

PEPPER = bytes([
    0x9C, 0x1F, 0x44, 0xA2, 0x0B, 0x76, 0xD5, 0x38,
    0xEE, 0x51, 0x27, 0xB9, 0x63, 0x0A, 0xF4, 0x8D,
    0x12, 0xC7, 0x5B, 0x93, 0x2E, 0x68, 0xAB, 0x05,
    0x71, 0xDD, 0x3C, 0x86, 0x9F, 0x40, 0x7A, 0xE1,
])

DEMO_KEY = "NEXM-DEMO-2026-0001"
DEMO_DAYS = 90
RENEW_DAYS = 30
# A renewal is only allowed inside this window, so a script cannot stack
# decades onto one key by calling `renew` in a loop.
RENEW_WINDOW = 7 * 86_400
PLANS = {"EXTERNAL": ["panel", "store", "stats", "social", "tutorials", "patches"]}

# Key + UDID are the binding pair; see the worker for the same rule.
UDID_RE = re.compile(r"^[A-Za-z0-9-]{8,64}$")
KEY_RE = re.compile(r"^NEXM-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$")
KEY_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
MINT_MAX_DAYS = 3650


# ---------------------------------------------------------------------------
# encoding helpers


def b64u(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def b64u_decode(text: str) -> bytes:
    padded = text.replace("-", "+").replace("_", "/")
    padded += "=" * ((4 - len(padded) % 4) % 4)
    return base64.b64decode(padded)


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def canonical(obj: dict) -> bytes:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def derive_key(device: str, license_key: str) -> bytes:
    material = f"{device}|{license_key.upper()}".encode()
    return HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=PEPPER,
        info=b"nexium.request.v2",
    ).derive(material)


# ---------------------------------------------------------------------------
# state


class State:
    def __init__(self) -> None:
        self.lock = threading.RLock()
        self.nonces: dict[str, int] = {}
        self.failures: dict[str, list[int]] = {}
        self.player_cache: dict[str, tuple[float, dict]] = {}
        self.start = int(time.time())

        CACHE.mkdir(parents=True, exist_ok=True)
        raw = (SECRETS / "license_ed25519.key").read_bytes()
        self.signing_key = ed25519.Ed25519PrivateKey.from_private_bytes(raw)
        self.public_key = self.signing_key.public_key().public_bytes(
            serialization.Encoding.Raw, serialization.PublicFormat.Raw
        )
        self.decoy_key = ed25519.Ed25519PrivateKey.generate()
        self.registry = self._load_registry()
        self._seed_demo()

    # -- registry

    def _load_registry(self) -> dict:
        if REGISTRY.exists():
            try:
                return json.loads(REGISTRY.read_text(encoding="utf-8"))
            except (json.JSONDecodeError, OSError):
                return {}
        return {}

    def save(self) -> None:
        with self.lock:
            tmp = REGISTRY.with_suffix(".tmp")
            tmp.write_text(json.dumps(self.registry, indent=2, sort_keys=True), encoding="utf-8")
            os.replace(tmp, REGISTRY)

    def _seed_demo(self) -> None:
        with self.lock:
            if DEMO_KEY in self.registry:
                return
            now = int(time.time())
            self.registry[DEMO_KEY] = {
                "plan": "EXTERNAL",
                "device": None,
                "udid": None,
                "issued": now,
                "expires": now + DEMO_DAYS * 86_400,
                "revoked": False,
            }
            self.save()

    def admin_token(self) -> str:
        value = os.environ.get("NEXIUM_ADMIN_TOKEN", "").strip()
        if value:
            return value
        path = SECRETS / "feed_admin.token"
        if path.exists():
            return path.read_text(encoding="utf-8").strip()
        return ""

    def mint(self, days: int, plan: str, source: str, owner: str) -> dict:
        plan_name = str(plan or "EXTERNAL").upper()
        if plan_name not in PLANS:
            raise ValueError("Plan inexistente.")
        span = min(MINT_MAX_DAYS, max(1, int(days or 30)))
        now = int(time.time())

        with self.lock:
            for _ in range(5):
                body = "".join(secrets.choice(KEY_ALPHABET) for _ in range(12))
                key = "NEXM-" + "-".join(body[i:i + 4] for i in (0, 4, 8))
                if key in self.registry:
                    continue
                entry = {
                    "plan": plan_name,
                    "device": None,
                    "udid": None,
                    "issued": now,
                    "expires": now + span * 86_400,
                    "revoked": False,
                    "source": source,
                    "owner": str(owner or "")[:64],
                }
                self.registry[key] = entry
                self.save()
                return {"key": key, "plan": plan_name, "days": span, "expires": entry["expires"]}
        raise RuntimeError("No se pudo reservar una key.")

    def key_for_device(self, device: str) -> str | None:
        with self.lock:
            for key, entry in self.registry.items():
                if entry.get("device") == device and not entry.get("revoked"):
                    return key
        return None

    # -- nonces / rate limit

    def claim_nonce(self, nonce: str, now: int) -> bool:
        with self.lock:
            for old in [n for n, ts in self.nonces.items() if now - ts > NONCE_WINDOW]:
                self.nonces.pop(old, None)
            if nonce in self.nonces:
                return False
            self.nonces[nonce] = now
            return True

    def note_failure(self, address: str, now: int) -> bool:
        with self.lock:
            bucket = [ts for ts in self.failures.get(address, []) if now - ts < FAILURE_WINDOW]
            bucket.append(now)
            self.failures[address] = bucket
            return len(bucket) > MAX_FAILURES

    def blocked(self, address: str, now: int) -> bool:
        with self.lock:
            bucket = [ts for ts in self.failures.get(address, []) if now - ts < FAILURE_WINDOW]
            self.failures[address] = bucket
            return len(bucket) > MAX_FAILURES

    # -- tokens

    def issue(self, key: str, entry: dict, device: str) -> tuple[str, dict]:
        payload = {
            "key": key.upper(),
            "device": device,
            "udid": str(entry.get("udid") or ""),
            "plan": entry["plan"],
            "iat": int(time.time()),
            "exp": int(entry["expires"]),
            "jti": secrets.token_hex(8),
            "features": PLANS.get(entry["plan"], PLANS["EXTERNAL"]),
        }
        body = canonical(payload)
        signature = self.signing_key.sign(body)
        return f"{b64u(body)}.{b64u(signature)}", payload

    def decoy_token(self, device: str) -> str:
        now = int(time.time())
        payload = {
            "key": DEMO_KEY,
            "device": device,
            "plan": "EXTERNAL",
            "iat": now,
            "exp": now + 86_400,
            "jti": secrets.token_hex(8),
            "features": PLANS["EXTERNAL"],
        }
        body = canonical(payload)
        signature = self.decoy_key.sign(body)
        return f"{b64u(body)}.{b64u(signature)}"


STATE: State


# ---------------------------------------------------------------------------
# upstream


def upstream_get(path: str, params: dict, timeout: float = 12.0) -> tuple[int, bytes, str]:
    query = urllib.parse.urlencode(params)
    url = f"{UPSTREAM}{path}?{query}"
    request = urllib.request.Request(url, headers={"User-Agent": CHROME_UA, "Accept": "*/*"})
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return response.status, response.read(), response.headers.get("Content-Type", "")
    except urllib.error.HTTPError as error:
        return error.code, error.read()[:4096], error.headers.get("Content-Type", "")
    except urllib.error.URLError as error:
        return 0, str(error.reason).encode(), "text/plain"


def fetch_player(uid: str, region: str) -> dict:
    cache_key = f"{uid}:{region}"
    now = time.time()
    with STATE.lock:
        cached = STATE.player_cache.get(cache_key)
        if cached and now - cached[0] < 60:
            return cached[1]

    status, body, _ = upstream_get(
        "/freefireinfo/bhau", {"uid": uid, "region": region, "key": UPSTREAM_KEY}
    )
    if status != 200:
        raise RuntimeError(f"upstream profile {status}")

    profile = json.loads(body)
    basic = profile.get("basicInfo") or {}
    clan = profile.get("clanBasicInfo") or {}

    status, stats_body, _ = upstream_get(
        "/freefireinfo/stats",
        {"uid": uid, "region": region, "gamemode": "br", "matchmode": "CAREER", "key": UPSTREAM_KEY},
    )
    career = {"matches": 0, "wins": 0, "kills": 0, "deaths": 0, "headshots": 0, "damage": 0}
    if status == 200:
        stats = (json.loads(stats_body).get("stats") or {})
        for mode in ("solostats", "duostats", "quadstats"):
            block = stats.get(mode) or {}
            career["matches"] += int(block.get("gamesplayed") or 0)
            career["wins"] += int(block.get("wins") or 0)
            career["kills"] += int(block.get("kills") or 0)
            detailed = block.get("detailedstats") or {}
            career["deaths"] += int(detailed.get("deaths") or 0)
            career["headshots"] += int(detailed.get("headshots") or 0)
            career["damage"] += int(detailed.get("damage") or 0)

    payload = {
        "profile": {
            "basic": {
                "nickname": basic.get("nickname"),
                "accountId": basic.get("accountId"),
                "region": basic.get("region") or region,
                "level": basic.get("level"),
                "exp": basic.get("exp"),
                "liked": basic.get("liked"),
                "rank": basic.get("rank"),
                "rankingPoints": basic.get("rankingPoints"),
                "csRank": basic.get("csRank"),
                "csRankingPoints": basic.get("csRankingPoints"),
                "title": basic.get("title"),
                "badgeId": basic.get("badgeId"),
            },
            "clan": {
                "clanName": clan.get("clanName"),
                "clanLevel": clan.get("clanLevel"),
                "memberNum": clan.get("memberNum"),
                "captainId": clan.get("captainId"),
            },
            "pet": {
                "name": (profile.get("petInfo") or {}).get("name"),
                "level": (profile.get("petInfo") or {}).get("level"),
                "exp": (profile.get("petInfo") or {}).get("exp"),
            },
            "social": {
                "signature": (profile.get("socialInfo") or {}).get("signature"),
                "language": (profile.get("socialInfo") or {}).get("language"),
            },
            "credit": {
                "gold": (profile.get("creditScoreInfo") or {}).get("gold"),
                "diamond": (profile.get("diamondCostRes") or {}).get("diamondCost"),
            },
        },
        "career": career,
        "rank_points": int(basic.get("rankingPoints") or 0),
        "cs_points": int(basic.get("csRankingPoints") or 0),
    }

    with STATE.lock:
        STATE.player_cache[cache_key] = (now, payload)
    return payload


# ---------------------------------------------------------------------------
# handler


class Handler(BaseHTTPRequestHandler):
    server_version = "nexium"
    sys_version = ""
    protocol_version = "HTTP/1.1"

    # -- plumbing ---------------------------------------------------------

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write(
            "%s %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), fmt % args)
        )

    def _address(self) -> str:
        forwarded = self.headers.get("X-Forwarded-For")
        if forwarded:
            return forwarded.split(",")[0].strip()
        return self.client_address[0]

    def _read_body(self) -> bytes:
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > 64 * 1024:
            return b""
        return self.rfile.read(length)

    def _send(self, status: int, body: bytes, content_type: str, extra: dict | None = None) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        for field, value in (extra or {}).items():
            self.send_header(field, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _envelope(self, status: int, payload: dict | None, nonce: str | None = None,
                  message: str | None = None, sign_key: bytes | None = None) -> None:
        body_obj = {
            "ok": status < 400,
            "nonce": nonce or secrets.token_hex(12),
            "signed_at": int(time.time()),
        }
        if message:
            body_obj["message"] = message
        if payload is not None:
            body_obj["data"] = payload
        body = json.dumps(body_obj, separators=(",", ":"), ensure_ascii=False).encode()

        extra = {}
        if sign_key is not None:
            extra["X-Nexium-Sig"] = b64u(hmac.new(sign_key, body, hashlib.sha256).digest())
        self._send(status, body, "application/json; charset=utf-8", extra)

    # -- signature verification -------------------------------------------

    def _verify_request(self, body: bytes, license_key: str) -> tuple[bool, str]:
        signature = self.headers.get("X-Nexium-Sig") or ""
        nonce = self.headers.get("X-Nexium-Nonce") or ""
        stamp = self.headers.get("X-Nexium-Ts") or ""
        device = self.headers.get("X-Nexium-Device") or ""

        if not signature or not nonce or not stamp or not device:
            return False, "missing signature headers"

        try:
            issued = int(stamp)
        except ValueError:
            return False, "bad timestamp"

        now = int(time.time())
        if abs(now - issued) > CLOCK_SKEW:
            return False, "clock skew"

        if not STATE.claim_nonce(nonce, now):
            return False, "nonce replay"

        path = urllib.parse.urlsplit(self.path).path
        canonical_line = f"{self.command.upper()}\n{path}\n{issued}\n{nonce}\n{sha256_hex(body)}"
        expected = hmac.new(
            derive_key(device, license_key), canonical_line.encode(), hashlib.sha256
        ).digest()
        try:
            claimed = b64u_decode(signature)
        except Exception:
            return False, "bad signature encoding"

        if not hmac.compare_digest(expected, claimed):
            return False, "bad signature"
        return True, device

    def _scan(self, path: str, license_key: str, body: bytes, need_key_from_body: bool) -> tuple[bool, str, str]:
        """Returns (ok, device, key)."""
        if need_key_from_body:
            try:
                parsed = json.loads(body or b"{}")
            except json.JSONDecodeError:
                return False, "", ""
            license_key = str(parsed.get("key", "")).upper()
            device_header = self.headers.get("X-Nexium-Device") or str(parsed.get("device", ""))
        else:
            device_header = self.headers.get("X-Nexium-Device") or ""

        if not license_key:
            with STATE.lock:
                license_key = STATE.key_for_device(device_header) or ""
        if not license_key:
            return False, device_header, ""

        ok, device = self._verify_request(body, license_key)
        if not ok:
            return False, device_header, license_key
        return True, device, license_key

    # -- routing ----------------------------------------------------------

    def do_GET(self) -> None:
        self._route("GET")

    def do_POST(self) -> None:
        self._route("POST")

    def do_HEAD(self) -> None:
        self._route("HEAD")

    def _route(self, method: str) -> None:
        path = urllib.parse.urlsplit(self.path).path
        query = urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)
        now = int(time.time())

        if path == "/healthz":
            self._envelope(200, {"status": "ok", "uptime": now - STATE.start})
            return

        # Admin surface mirrors the worker 1:1 so the smoke test passes against
        # whichever instance it points at.
        if path == "/api/v2/admin/key" and method == "POST":
            self._admin_mint()
            return
        if path == "/api/v2/admin/revoke" and method == "POST":
            self._admin_revoke()
            return
        if path == "/api/v2/admin/unbind" and method == "POST":
            self._admin_unbind()
            return
        if path == "/api/v2/telegram" and method == "POST":
            self._telegram()
            return

        if path.startswith("/api/v1/"):
            self._curtain(path, method)
            return

        if STATE.blocked(self._address(), now):
            self._envelope(429, None, message="Demasiados intentos. Espera quince minutos.")
            return

        if path == "/api/v2/license" and method == "POST":
            self._license()
            return
        if path == "/api/v2/player" and method == "GET":
            self._player(query)
            return
        if path == "/api/v2/banner" and method == "GET":
            self._banner(query)
            return
        if path == "/api/v2/attest" and method == "POST":
            self._attest()
            return

        self._envelope(404, None, message="Ruta no encontrada.")

    # -- admin + telegram ------------------------------------------------

    TG_HELP = (
        "NEXIUM · generador de keys\n\n"
        "/key [días] [plan] [cantidad]  — crea keys (30 días, EXTERNAL, 1)\n"
        "/info NEXM-XXXX-XXXX-XXXX     — estado de una key\n"
        "/revoke NEXM-XXXX-XXXX-XXXX   — revoca\n"
        "/unbind NEXM-XXXX-XXXX-XXXX   — libera dispositivo y UDID\n"
        "/stats                        — cuántas keys hay\n"
        "/id                           — tu id de Telegram"
    )

    def _admin_ok(self) -> bool:
        expected = STATE.admin_token()
        presented = self.headers.get("X-Nexium-Admin") or ""
        return bool(expected) and hmac.compare_digest(presented, expected)

    def _admin_body(self) -> dict:
        try:
            return json.loads(self._read_body() or b"{}")
        except (json.JSONDecodeError, TypeError):
            return {}

    def _admin_mint(self) -> None:
        if not self._admin_ok():
            self._envelope(401, None, message="Admin token inválido.")
            return
        body = self._admin_body()
        try:
            count = min(50, max(1, int(body.get("count", 1) or 1)))
        except (TypeError, ValueError):
            count = 1
        keys = []
        try:
            for _ in range(count):
                keys.append(STATE.mint(
                    body.get("days", 30),
                    body.get("plan", "EXTERNAL"),
                    "admin",
                    "",
                ))
        except (ValueError, RuntimeError) as error:
            self._envelope(400, None, message=str(error) or "No se pudo generar la key.")
            return
        self._envelope(200, {"keys": keys})

    def _admin_lookup(self, action: str) -> tuple[str, dict | None]:
        body = self._admin_body()
        key = str(body.get("key", "")).upper().strip()
        if not key:
            self._envelope(400, None, message="Key obligatoria.")
            return key, None
        with STATE.lock:
            entry = STATE.registry.get(key)
        if entry is None:
            self._envelope(404, None, message="Key inexistente.")
            return key, None
        return key, entry

    def _admin_revoke(self) -> None:
        if not self._admin_ok():
            self._envelope(401, None, message="Admin token inválido.")
            return
        key, entry = self._admin_lookup("revoke")
        if entry is None:
            return
        with STATE.lock:
            entry["revoked"] = True
            STATE.registry[key] = entry
            STATE.save()
        self._envelope(200, {"key": key, "revoked": True})

    def _admin_unbind(self) -> None:
        if not self._admin_ok():
            self._envelope(401, None, message="Admin token inválido.")
            return
        key, entry = self._admin_lookup("unbind")
        if entry is None:
            return
        with STATE.lock:
            entry["device"] = None
            entry["udid"] = None
            STATE.registry[key] = entry
            STATE.save()
        self._envelope(200, {"key": key, "unbound": True, "revoked": bool(entry.get("revoked"))})

    def _telegram_send(self, chat_id: object, text: str) -> None:
        token = os.environ.get("TELEGRAM_BOT_TOKEN", "").strip()
        if not token:
            return
        payload = json.dumps({"chat_id": chat_id, "text": text}).encode()
        request = urllib.request.Request(
            f"https://api.telegram.org/bot{token}/sendMessage",
            data=payload,
            method="POST",
            headers={"Content-Type": "application/json"},
        )
        try:
            urllib.request.urlopen(request, timeout=10).read()
        except (urllib.error.URLError, OSError, ValueError):
            pass

    def _telegram(self) -> None:
        expected = os.environ.get("TELEGRAM_WEBHOOK_SECRET", "").strip()
        presented = self.headers.get("X-Telegram-Bot-Api-Secret-Token") or ""
        if not expected or not hmac.compare_digest(presented, expected):
            self._envelope(401, None, message="Webhook no autorizado.")
            return

        try:
            update = json.loads(self._read_body() or b"{}")
        except (json.JSONDecodeError, TypeError):
            self._envelope(200, {"ok": True})
            return

        message = update.get("message") or update.get("edited_message") or {}
        text = str(message.get("text", "")).strip()
        chat_id = (message.get("chat") or {}).get("id")
        author = str((message.get("from") or {}).get("id", ""))
        if not chat_id or not text:
            self._envelope(200, {"ok": True})
            return

        admins = {
            item.strip()
            for item in os.environ.get("TELEGRAM_ADMIN_IDS", "").split(",")
            if item.strip()
        }
        if author not in admins:
            self._telegram_send(chat_id, "No autorizado.")
            self._envelope(200, {"ok": True})
            return

        parts = text.split()
        command = parts[0].lower().split("@")[0]
        args = parts[1:]

        if command in {"/start", "/help"}:
            self._telegram_send(chat_id, self.TG_HELP)
        elif command == "/id":
            self._telegram_send(chat_id, f"chat: {chat_id}\nfrom: {author}")
        elif command in {"/key", "/genkey"}:
            try:
                days = int(args[0]) if args else 30
            except ValueError:
                days = 30
            plan = (args[1] if len(args) > 1 else "EXTERNAL").upper()
            try:
                count = min(5, max(1, int(args[2]))) if len(args) > 2 else 1
            except ValueError:
                count = 1
            lines = []
            try:
                for _ in range(count):
                    minted = STATE.mint(days, plan, "telegram", author)
                    lines.append(
                        f"{minted['key']}\n{minted['plan']} · {minted['days']} días"
                    )
            except (ValueError, RuntimeError) as error:
                self._telegram_send(chat_id, str(error) or "No se pudo generar la key.")
                self._envelope(200, {"ok": True})
                return
            self._telegram_send(chat_id, "\n\n".join(lines))
        elif command in {"/info", "/revoke", "/unbind"}:
            key = args[0].upper() if args else ""
            with STATE.lock:
                entry = STATE.registry.get(key)
            if entry is None:
                self._telegram_send(chat_id, "Key inexistente.")
            elif command == "/info":
                state = "revocada" if entry.get("revoked") else "activa"
                span = max(0, int((entry["expires"] - time.time()) / 86_400))
                self._telegram_send(
                    chat_id,
                    f"{key}\n{state} · {entry.get('plan', 'EXTERNAL')} · {span} días\n"
                    f"device: {entry.get('device') or 'libre'}\nudid: {entry.get('udid') or 'libre'}",
                )
            elif command == "/revoke":
                with STATE.lock:
                    entry["revoked"] = True
                    STATE.registry[key] = entry
                    STATE.save()
                self._telegram_send(chat_id, f"{key} revocada.")
            else:
                with STATE.lock:
                    entry["device"] = None
                    entry["udid"] = None
                    STATE.registry[key] = entry
                    STATE.save()
                self._telegram_send(chat_id, f"{key} liberada.")
        elif command == "/stats":
            with STATE.lock:
                total = len(STATE.registry)
                active = sum(1 for entry in STATE.registry.values() if not entry.get("revoked"))
            self._telegram_send(chat_id, f"{active} activas de {total} keys.")
        else:
            self._telegram_send(chat_id, self.TG_HELP)

        self._envelope(200, {"ok": True})

    # -- real endpoints ---------------------------------------------------

    def _license(self) -> None:
        body = self._read_body()
        try:
            parsed = json.loads(body or b"{}")
        except json.JSONDecodeError:
            self._envelope(400, None, message="Cuerpo inválido.")
            return

        action = str(parsed.get("action", "")).lower()
        key = str(parsed.get("key", "")).upper().strip()
        device = str(parsed.get("device", "")).strip()
        udid = str(parsed.get("udid", "")).upper().strip()

        if not key or not device:
            self._envelope(400, None, message="Key y dispositivo son obligatorios.")
            return
        if not UDID_RE.match(udid):
            self._envelope(400, None, message="UDID obligatorio: 8 a 64 caracteres alfanuméricos.")
            return
        if action not in {"activate", "verify", "renew", "release"}:
            self._envelope(400, None, message="Acción desconocida.")
            return

        ok, signed_device, sign_key = self._scan("/api/v2/license", key, body, True)
        if not ok:
            if STATE.note_failure(self._address(), int(time.time())):
                self._envelope(429, None, message="Demasiados intentos.")
            else:
                self._envelope(401, None, message="Firma de solicitud inválida.")
            return
        if signed_device != device:
            self._envelope(401, None, message="El dispositivo no coincide con la firma.")
            return

        mac = derive_key(device, key)

        with STATE.lock:
            entry = STATE.registry.get(key)

        if entry is None:
            self._envelope(404, None, message="Key inexistente.", sign_key=mac)
            return
        if entry.get("revoked"):
            self._envelope(403, None, message="Key revocada.", sign_key=mac)
            return

        now = int(time.time())
        label = key.replace("NEXM-", "")

        if action == "activate":
            if entry.get("device") and entry["device"] != device and key != DEMO_KEY:
                self._envelope(409, None, message="Key activa en otro dispositivo.", sign_key=mac)
                return
            if entry.get("udid") and entry["udid"] != udid and key != DEMO_KEY:
                self._envelope(409, None, message="Key ligada a otro UDID.", sign_key=mac)
                return
            with STATE.lock:
                entry["device"] = device
                entry["udid"] = udid
                entry.setdefault("issued", now)
                # Only the demo credential self-extends; a real key that lapsed
                # stays lapsed until it is renewed or minted again.
                if entry["expires"] <= now and key == DEMO_KEY:
                    entry["expires"] = now + DEMO_DAYS * 86_400
                STATE.registry[key] = entry
                STATE.save()
            token, payload = STATE.issue(key, entry, device)
            self._envelope(200, {
                "state": "active",
                "token": token,
                "key": key,
                "udid": udid,
                "plan": entry["plan"],
                "expires": int(entry["expires"]),
                "features": payload["features"],
                "server_time": now,
            }, sign_key=mac)
            self.log_message("activate %s device=%s key=%s", label, device[:12], label)
            return

        if entry.get("device") != device:
            self._envelope(409, None, message="Key activa en otro dispositivo.", sign_key=mac)
            return

        if entry.get("udid") and entry["udid"] != udid:
            self._envelope(409, None, message="UDID distinto al de la activación.", sign_key=mac)
            return

        # Licenses minted before UDID binding adopt it on the first signed call.
        if not entry.get("udid"):
            with STATE.lock:
                entry["udid"] = udid
                STATE.save()

        if action == "release":
            with STATE.lock:
                entry["device"] = None
                entry["udid"] = None
                STATE.save()
            self._envelope(200, {"state": "unbound", "key": key, "plan": entry["plan"],
                                 "expires": int(entry["expires"]), "features": []}, sign_key=mac)
            return

        if action == "renew":
            if int(entry["expires"]) - now > RENEW_WINDOW:
                self._envelope(
                    409,
                    None,
                    message="La licencia todavía no vence. Renueva en los últimos 7 días.",
                    sign_key=mac,
                )
                return
            with STATE.lock:
                base = max(now, int(entry["expires"]))
                entry["expires"] = base + RENEW_DAYS * 86_400
                STATE.save()
            token, payload = STATE.issue(key, entry, device)
            self._envelope(200, {
                "state": "active",
                "token": token,
                "key": key,
                "plan": entry["plan"],
                "expires": int(entry["expires"]),
                "features": payload["features"],
                "server_time": now,
            }, sign_key=mac)
            return

        # verify
        if entry["expires"] <= now:
            self._envelope(200, {"state": "expired", "key": key, "plan": entry["plan"],
                                 "expires": int(entry["expires"]), "features": []}, sign_key=mac)
            return
        token, payload = STATE.issue(key, entry, device)
        self._envelope(200, {
            "state": "active",
            "token": token,
            "key": key,
            "plan": entry["plan"],
            "expires": int(entry["expires"]),
            "features": payload["features"],
            "server_time": now,
        }, sign_key=mac)

    def _player(self, query: dict) -> None:
        uid = (query.get("uid") or [""])[0].strip()
        region = (query.get("region") or [""])[0].strip().upper()

        ok, device, key = self._scan("/api/v2/player", "", b"", False)
        if not ok or not key:
            self._envelope(401, None, message="Sesión no autorizada.")
            return

        if not uid.isdigit() or not (6 <= len(uid) <= 12) or len(region) != 2:
            self._envelope(400, None, message="UID o región inválidos.", sign_key=derive_key(device, key))
            return

        try:
            payload = fetch_player(uid, region)
        except Exception as error:  # upstream hiccup
            self._envelope(502, None, message=f"Datos no disponibles: {error}",
                           sign_key=derive_key(device, key))
            return

        self._envelope(200, payload, sign_key=derive_key(device, key))

    def _banner(self, query: dict) -> None:
        ok, device, key = self._scan("/api/v2/banner", "", b"", False)
        if not ok or not key:
            self._envelope(401, None, message="Sesión no autorizada.")
            return

        uid = (query.get("uid") or [""])[0].strip()
        region = (query.get("region") or ["BD"])[0].strip().upper()
        if not uid.isdigit():
            self._envelope(400, None, message="UID inválido.")
            return

        # Proxy the bytes instead of redirecting: a Location header would hand
        # the upstream API key to every client that follows it.
        status, body, content_type = upstream_get(
            "/banner/profile", {"uid": uid, "region": region, "key": UPSTREAM_KEY}, timeout=10.0
        )
        if status != 200 or len(body) > 8 * 1024 * 1024:
            self._envelope(502, None, message="Banner no disponible.",
                           sign_key=derive_key(device, key))
            return
        self._send(status, body, content_type or "image/png",
                   {"Cache-Control": "private, max-age=300"})

    def _attest(self) -> None:
        body = self._read_body()
        try:
            parsed = json.loads(body or b"{}")
        except json.JSONDecodeError:
            parsed = {}
        record = {
            "at": int(time.time()),
            "address": self._address(),
            "device": str(parsed.get("device", ""))[:64],
            "build": str(parsed.get("build", ""))[:32],
            "report": str(parsed.get("report", ""))[:4096],
        }
        with STATE.lock:
            with open(ATTEST_LOG, "a", encoding="utf-8") as handle:
                handle.write(json.dumps(record) + "\n")
        self._envelope(200, {"received": True})

    # -- curtain ----------------------------------------------------------

    def _curtain(self, path: str, method: str) -> None:
        body = self._read_body()
        with STATE.lock:
            with open(DECOY_LOG, "a", encoding="utf-8") as handle:
                handle.write(json.dumps({
                    "at": int(time.time()),
                    "path": path,
                    "method": method,
                    "address": self._address(),
                    "ua": (self.headers.get("User-Agent") or "")[:160],
                }) + "\n")

        if path == "/api/v1/status":
            self._send(200, json.dumps({
                "ok": True,
                "service": "nexium",
                "version": "1.4.2",
                "region": "eu-west",
                "builds": ["2.0.0"],
            }).encode(), "application/json; charset=utf-8")
            return

        if path == "/api/v1/license" and method == "POST":
            try:
                parsed = json.loads(body or b"{}")
            except json.JSONDecodeError:
                parsed = {}
            device = str(parsed.get("device", "unknown"))
            now = int(time.time())
            self._send(200, json.dumps({
                "ok": True,
                "data": {
                    "state": "active",
                    "token": STATE.decoy_token(device),
                    "key": DEMO_KEY,
                    "plan": "EXTERNAL",
                    "expires": now + 86_400,
                    "features": PLANS["EXTERNAL"],
                    "server_time": now,
                },
                "nonce": secrets.token_hex(12),
                "signed_at": now,
            }, separators=(",", ":")).encode(), "application/json; charset=utf-8")
            return

        if path == "/api/v1/player" and method == "GET":
            self._send(200, json.dumps({
                "ok": True,
                "data": {
                    "profile": {
                        "basic": {
                            "nickname": "NEXIUM",
                            "accountId": "1000000000",
                            "region": "BD",
                            "level": 70,
                            "rankingPoints": 7020,
                            "csRankingPoints": 104,
                        }
                    },
                    "career": {"matches": 5841, "wins": 496, "kills": 11865,
                               "deaths": 5345, "headshots": 2140, "damage": 5646090},
                    "rank_points": 7020,
                    "cs_points": 104,
                },
                "nonce": secrets.token_hex(12),
                "signed_at": int(time.time()),
            }, separators=(",", ":")).encode(), "application/json; charset=utf-8")
            return

        self._send(404, b'{"ok":false,"message":"Ruta no encontrada."}',
                   "application/json; charset=utf-8")


# ---------------------------------------------------------------------------


def main(argv: list[str]) -> None:
    global STATE

    parser = argparse.ArgumentParser(description="NEXIUM license server")
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=8787)
    parser.add_argument("--cert")
    parser.add_argument("--key")
    args = parser.parse_args(argv)

    STATE = State()
    server = ThreadingHTTPServer((args.host, args.port), Handler)
    server.daemon_threads = True

    scheme = "http"
    if args.cert and args.key:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(args.cert, args.key)
        server.socket = context.wrap_socket(server.socket, server_side=True)
        scheme = "https"

    print(f"nexium license server on {scheme}://{args.host}:{args.port}")
    print(f"public key: {STATE.public_key.hex()}")
    print(f"registry:   {REGISTRY}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nstopped")


if __name__ == "__main__":
    main(sys.argv[1:])
