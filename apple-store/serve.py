"""Static preview server with a small Free Fire API proxy.

Serves the Jvztxn folder so /apple-store/index.html keeps working, and adds:
  /api/player?uid=...&region=...
  /api/banner?uid=...&region=...
The premium API key stays on the server instead of inside the page.
"""

from __future__ import annotations

import datetime as dt
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE = Path(__file__).resolve().parent / ".cache"
CACHE.mkdir(exist_ok=True)
LICENSE_FILE = CACHE / "licenses.json"

KEY_RE = re.compile(r"^NEXM-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$")
DEMO_KEY = "NEXM-DEMO-2026-0001"
PLAN_DAYS = 90
RENEW_DAYS = 30


def canonical_key(value: str) -> str:
    key = (value or "").strip().upper()
    if key.startswith("APST-"):
        key = "NEXM-" + key[5:]
    return key

BASE = "https://siambhau69.eu.cc"
API_KEY = os.environ.get("FF_API_KEY", "FFAPI-PREM-90-Romananout-X16")
UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36"
)
TTL = 240.0
_lock = threading.RLock()
_cache: dict[tuple[str, str], tuple[float, dict]] = {}
_banner_hits: dict[str, Path] = {}


def api_get(path: str, params: dict[str, str], timeout: float = 30.0) -> bytes:
    query = urllib.parse.urlencode({**params, "key": API_KEY})
    request = urllib.request.Request(
        f"{BASE}{path}?{query}",
        headers={"User-Agent": UA, "Accept": "application/json", "Accept-Language": "en-US,en;q=0.9"},
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return response.read()


def load_licenses() -> dict:
    with _lock:
        if LICENSE_FILE.exists():
            try:
                data = json.loads(LICENSE_FILE.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    return data
            except Exception as error:
                print("license read error", type(error).__name__, error)
                return {}
        today = dt.date.today()
        seed = {
            DEMO_KEY: {
                "plan": "Premium",
                "expires": (today + dt.timedelta(days=PLAN_DAYS)).isoformat(),
                "device": None,
                "label": None,
                "activated_at": None,
                "renewals": 0,
            }
        }
        save_licenses(seed)
        return seed


def save_licenses(data: dict) -> None:
    with _lock:
        tmp = LICENSE_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
        tmp.replace(LICENSE_FILE)


def license_state(key: str, device: str) -> dict:
    key = canonical_key(key)
    device = (device or "").strip()
    if not KEY_RE.match(key):
        return {"ok": False, "status": "invalid", "detail": "Formato de key incorrecto."}

    data = load_licenses()
    entry = data.get(key)
    if not entry:
        return {"ok": False, "status": "invalid", "detail": "Key no reconocida."}

    expires = entry.get("expires") or ""
    try:
        expired = dt.date.fromisoformat(expires) < dt.date.today()
    except ValueError:
        expired = False

    bound = entry.get("device")
    if expired:
        status = "expired"
    elif not bound:
        status = "unbound"
    elif device and bound == device:
        status = "active"
    else:
        status = "device_mismatch"

    return {
        "ok": status in {"active", "unbound"},
        "status": status,
        "plan": entry.get("plan") or "Premium",
        "expires": expires,
        "activatedAt": entry.get("activated_at"),
        "renewals": entry.get("renewals") or 0,
        "label": entry.get("label") or "",
        "device": device[:8] if status == "active" else None,
        "detail": {
            "invalid": "Key no reconocida.",
            "expired": "La key caducó.",
            "device_mismatch": "La key está activa en otro dispositivo.",
        }.get(status, ""),
    }


def license_action(key: str, device: str, action: str, label: str = "") -> dict:
    key = canonical_key(key)
    device = (device or "").strip()
    if not KEY_RE.match(key):
        return {"ok": False, "status": "invalid", "detail": "Formato de key incorrecto."}
    if not device:
        return {"ok": False, "status": "invalid", "detail": "Dispositivo no identificado."}

    data = load_licenses()
    entry = data.get(key)
    if not entry:
        return {"ok": False, "status": "invalid", "detail": "Key no reconocida."}

    try:
        expired = dt.date.fromisoformat(entry.get("expires") or "") < dt.date.today()
    except ValueError:
        expired = False

    bound = entry.get("device")
    if expired:
        return {"ok": False, "status": "expired", "detail": "La key caducó."}

    if action == "activate":
        # The demo key is a test credential: any browser that holds it may take
        # the binding, so a cleared localStorage does not brick the local panel.
        if bound and bound != device and key != DEMO_KEY:
            return {"ok": False, "status": "device_mismatch", "detail": "La key está activa en otro dispositivo."}
        entry["device"] = device
        entry["label"] = label[:64]
        entry["activated_at"] = entry.get("activated_at") or dt.datetime.now().isoformat(timespec="seconds")
    elif action == "release":
        if bound and bound != device:
            return {"ok": False, "status": "device_mismatch", "detail": "Solo el dispositivo activo puede liberar la key."}
        entry["device"] = None
        entry["label"] = None
        entry["activated_at"] = None
    elif action == "renew":
        if bound and bound != device:
            return {"ok": False, "status": "device_mismatch", "detail": "Solo el dispositivo activo puede renovar."}
        base = dt.date.fromisoformat(entry.get("expires") or dt.date.today().isoformat())
        entry["expires"] = (max(base, dt.date.today()) + dt.timedelta(days=RENEW_DAYS)).isoformat()
        entry["renewals"] = int(entry.get("renewals") or 0) + 1
    else:
        return {"ok": False, "status": "invalid", "detail": "Acción desconocida."}

    data[key] = entry
    save_licenses(data)
    result = license_state(key, device)
    result["label"] = entry.get("label")
    return result


def career_totals(payload: dict) -> dict | None:
    stats = payload.get("stats") or {}
    buckets = [stats.get("solostats"), stats.get("duostats"), stats.get("quadstats")]
    totals = {"matches": 0, "wins": 0, "kills": 0, "deaths": 0, "headshotKills": 0, "damage": 0, "topN": 0}
    found = False
    for bucket in buckets:
        if not isinstance(bucket, dict):
            continue
        found = True
        totals["matches"] += int(bucket.get("gamesplayed") or 0)
        totals["wins"] += int(bucket.get("wins") or 0)
        totals["kills"] += int(bucket.get("kills") or 0)
        detail = bucket.get("detailedstats") or {}
        totals["deaths"] += int(detail.get("deaths") or 0)
        totals["headshotKills"] += int(detail.get("headshotkills") or 0)
        totals["damage"] += int(detail.get("damage") or 0)
        totals["topN"] += int(detail.get("topntimes") or 0)
    if not found:
        return None
    totals["kd"] = round(totals["kills"] / max(1, totals["deaths"]), 2)
    totals["headshotRate"] = round(100 * totals["headshotKills"] / max(1, totals["kills"]), 1)
    return totals


def build_player(uid: str, region: str) -> dict:
    key = (uid, region)
    now = time.time()
    with _lock:
        cached = _cache.get(key)
        if cached and now - cached[0] < TTL:
            return cached[1]

    previous = cached[1] if cached else None

    try:
        profile = json.loads(api_get("/freefireinfo/bhau", {"uid": uid, "region": region}).decode("utf-8"))
    except Exception as error:
        if previous:
            print("profile fallback", type(error).__name__, error)
            return previous
        raise

    basic = profile.get("basicInfo") or {}
    clan = profile.get("clanBasicInfo") or {}
    captain = profile.get("captainBasicInfo") or {}
    social = profile.get("socialInfo") or {}
    prime = basic.get("primeInfo") or {}

    career = None
    time.sleep(1.2)
    for attempt in range(2):
        try:
            raw = api_get(
                "/freefireinfo/stats",
                {"uid": uid, "region": region, "gamemode": "br", "matchmode": "CAREER"},
            )
            career = career_totals(json.loads(raw.decode("utf-8")))
            if career:
                break
        except urllib.error.HTTPError as error:
            if error.code == 429 and attempt == 0:
                time.sleep(3.0)
                continue
            print("stats error", error.code)
            break
        except Exception as error:  # network hiccup: profile still useful
            print("stats error", type(error).__name__, error)
            break

    if not career and previous:
        career = previous.get("career")

    player = {
        "ok": bool(basic.get("accountId")),
        "uid": str(basic.get("accountId") or uid),
        "name": basic.get("nickname") or f"UID {uid}",
        "region": basic.get("region") or region,
        "level": basic.get("level") or 0,
        "exp": basic.get("exp") or 0,
        "rank": basic.get("rank") or 0,
        "rankingPoints": basic.get("rankingPoints") or 0,
        "csRank": basic.get("csRank") or 0,
        "csRankingPoints": basic.get("csRankingPoints") or 0,
        "seasonId": basic.get("seasonId") or 0,
        "maxRank": basic.get("maxRank") or 0,
        "csMaxRank": basic.get("csMaxRank") or 0,
        "liked": basic.get("liked") or 0,
        "hasElitePass": bool(basic.get("hasElitePass")),
        "primeLevel": prime.get("primeLevel") or 0,
        "badges": basic.get("badgeCnt") or 0,
        "releaseVersion": basic.get("releaseVersion") or "",
        "createdAt": basic.get("createAt") or "",
        "lastLoginAt": basic.get("lastLoginAt") or "",
        "signature": social.get("signature") or "",
        "clan": {
            "name": clan.get("clanName") or "",
            "level": clan.get("clanLevel") or 0,
            "members": clan.get("memberNum") or 0,
            "capacity": clan.get("capacity") or 0,
            "captain": captain.get("nickname") or "",
        },
        "career": career,
    }
    with _lock:
        _cache[key] = (now if career else now - TTL + 30, player)
    return player


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def log_message(self, fmt: str, *args) -> None:
        print("[preview]", fmt % args)

    def _send(self, status: int, body: bytes, content_type: str, cache: str = "no-store") -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)
        query = urllib.parse.parse_qs(parsed.query)
        uid = (query.get("uid") or [""])[0].strip()
        region = (query.get("region") or ["BD"])[0].strip().upper()

        if parsed.path.startswith("/apple-store/.cache"):
            self._send(403, b"forbidden", "text/plain")
            return

        if parsed.path == "/api/license":
            key = (query.get("key") or [""])[0]
            device = (query.get("device") or [""])[0]
            state = license_state(key, device)
            self._send(200, json.dumps(state, ensure_ascii=False).encode("utf-8"), "application/json")
            return

        if parsed.path == "/api/player":
            if not uid:
                self._send(400, b'{"ok":false,"error":"uid required"}', "application/json")
                return
            try:
                player = build_player(uid, region)
                self._send(200, json.dumps(player, ensure_ascii=False).encode("utf-8"), "application/json")
            except Exception as error:
                print("player error", type(error).__name__, error)
                self._send(502, b'{"ok":false,"error":"api unavailable"}', "application/json")
            return

        if parsed.path == "/api/banner":
            if not uid:
                self._send(400, b"missing uid", "text/plain")
                return
            cached = CACHE / f"banner-{uid}-{region}.png"
            _banner_hits[uid] = cached
            if not cached.exists() or time.time() - cached.stat().st_mtime > 3600:
                try:
                    body = api_get("/banner/profile", {"uid": uid, "region": region})
                    cached.write_bytes(body)
                except Exception as error:
                    print("banner error", type(error).__name__, error)
                    self._send(502, b"banner unavailable", "text/plain")
                    return
            body = cached.read_bytes()
            self._send(200, body, "image/png", "public, max-age=1800")
            return

        super().do_GET()

    def do_POST(self) -> None:  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path != "/api/license":
            self._send(404, b'{"ok":false,"error":"not found"}', "application/json")
            return

        try:
            length = int(self.headers.get("Content-Length") or 0)
            if length <= 0 or length > 8192:
                raise ValueError("bad length")
            body = json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            self._send(400, b'{"ok":false,"status":"invalid","detail":"Solicitud invalida."}', "application/json")
            return

        result = license_action(
            str(body.get("key") or ""),
            str(body.get("device") or ""),
            str(body.get("action") or ""),
            str(body.get("label") or ""),
        )
        status = 200 if result.get("ok") else 409
        self._send(status, json.dumps(result, ensure_ascii=False).encode("utf-8"), "application/json")


class PreviewServer(ThreadingHTTPServer):
    """Browsers abort video and model streams all the time. That is not an error
    worth a traceback on every seek, so drop only the connection-level ones."""

    def handle_error(self, request, client_address) -> None:
        exc = sys.exc_info()[1]
        if isinstance(exc, (ConnectionResetError, ConnectionAbortedError, BrokenPipeError)):
            return
        super().handle_error(request, client_address)


def main() -> None:
    port = int(os.environ.get("PORT", "8766"))
    server = PreviewServer(("0.0.0.0", port), Handler)
    print(f"preview on http://0.0.0.0:{port}/apple-store/index.html")
    server.serve_forever()


if __name__ == "__main__":
    main()
