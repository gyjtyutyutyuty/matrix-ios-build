#!/usr/bin/env python3
"""X-TERMINIO license server (drop-in replacement for the bot API).

Endpoints
    POST /api/validate   {"key": "...", "device_id": "..."}
         -> {"valid": true,  "state": "valid",   "message": "KEY VALIDA"}
         -> {"valid": false, "state": "invalid", "message": "..."}
    POST /api/generate   {"count": 5, "days": 30, "note": "..."}
         (header: X-Admin-Token) -> {"keys": [...]}
    GET  /api/key/<key>  -> key record
    POST /api/revoke     {"key": "..."} (X-Admin-Token) -> {"revoked": true}
    GET  /api/health

Key format: Cracked by:@jvztxn-XXXXX-XXXXX-XXXXX (Crockford base32).
Change it with --prefix or KEY_PREFIX.
Keys bind to the first device that validates them unless --no-bind is set.

Run
    python server.py --port 8080
    python server.py --port 8080 --admin secret --no-bind

Environment: ADMIN_TOKEN, PORT, DB_PATH, BIND_DEVICE
"""
import argparse
import json
import os
import secrets
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlparse

ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

# Keys minted here are bound to this machine unless they are mirrored to the
# app's edge. The IPA never reads this store, so a key that only exists in
# keys.json answers "Key inexistente" no matter how valid it is locally.
NEXIUM_API = os.environ.get("NEXIUM_API", "https://nexium-edge.burgoajustin.workers.dev").rstrip("/")
NEXIUM_ADMIN = os.environ.get("NEXIUM_ADMIN", "").strip()
NEXIUM_TOKEN_FILE = (
    Path(__file__).resolve().parents[1] / "apple-store" / "ios" / "secrets" / "feed_admin.token"
)


def nexium_admin_token() -> str:
    if NEXIUM_ADMIN:
        return NEXIUM_ADMIN
    try:
        return NEXIUM_TOKEN_FILE.read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def nexium_register(entries: list[tuple[str, int | None]]) -> dict:
    """Mirrors keys into the edge registry so the IPA can activate them.

    `entries` is (key, expires) where expires is a unix timestamp or None for
    the server default. Failures are returned, never raised: a keygen that
    cannot reach the edge must still hand the operator its local keys.
    """
    token = nexium_admin_token()
    if not token:
        return {"ok": False, "error": "sin NEXIUM_ADMIN"}
    payload = {
        "keys": [
            {"key": key, "expires": int(expires)} if expires else {"key": key}
            for key, expires in entries
        ]
    }
    request = urllib.request.Request(
        NEXIUM_API + "/api/v2/admin/import",
        data=json.dumps(payload).encode("utf-8"),
        method="POST",
        headers={
            "Content-Type": "application/json",
            "X-Nexium-Admin": token,
            "User-Agent": "Nexium/2.0.0 CFNetwork/1498.700.2 Darwin/23.6.0",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            answer = json.loads(response.read().decode("utf-8", "replace") or "{}")
    except (urllib.error.URLError, OSError, ValueError) as error:
        return {"ok": False, "error": str(error)[:200]}
    data = answer.get("data") or {}
    return {
        "ok": bool(answer.get("ok")),
        "imported": len(data.get("imported") or []),
        "skipped": len(data.get("skipped") or []),
    }


def new_key(prefix="", groups=3, size=5):
    body = "-".join(
        "".join(secrets.choice(ALPHABET) for _ in range(size))
        for _ in range(groups)
    )
    return f"{prefix}{body}"


class Store:
    def __init__(self, path):
        self.path = path
        self.lock = threading.Lock()
        self.data = {"keys": {}}
        if os.path.exists(path):
            with open(path, "r", encoding="utf-8") as f:
                self.data = json.load(f)

    def save(self):
        tmp = self.path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(self.data, f, indent=2)
        os.replace(tmp, self.path)

    @staticmethod
    def _norm(key):
        return "".join(str(key).split()).casefold()

    def lookup(self, key):
        rec = self.data["keys"].get(key)
        if rec:
            return rec
        # Exact normalized match only. The old suffix/prefix tolerance let a
        # truncated copy of a real key (`...ABC123` of `PREFIX-...ABC123`)
        # resolve to the full record, which is a key-guessing oracle.
        norm = self._norm(key)
        for stored, item in self.data["keys"].items():
            if self._norm(stored) == norm:
                return item
        return None

    def generate(self, count, days, note, prefix="", max_devices=1):
        out = []
        now = int(time.time())
        with self.lock:
            for _ in range(max(1, min(count, 500))):
                key = new_key(prefix)
                while key in self.data["keys"]:
                    key = new_key(prefix)
                self.data["keys"][key] = {
                    "key": key,
                    "created": now,
                    "expires": None if days <= 0 else now + days * 86400,
                    "revoked": False,
                    "device_id": None,
                    "devices": [],
                    "device_count": 0,
                    "max_devices": 1,
                    "note": note,
                    "last_seen": None,
                }
                out.append(key)
            self.save()
        return out

    def create_exact(self, key, days, note, max_devices=1):
        now = int(time.time())
        with self.lock:
            if key in self.data["keys"]:
                raise KeyError(key)
            self.data["keys"][key] = {
                "key": key,
                "created": now,
                "expires": None if days <= 0 else now + days * 86400,
                "revoked": False,
                "device_id": None,
                "devices": [],
                "device_count": 0,
                "max_devices": 1,
                "note": note,
                "last_seen": None,
            }
            self.save()
        return key

    def validate(self, key, device_id, bind=True, ip=None):
        with self.lock:
            rec = self.lookup(key)
            now = int(time.time())
            if not rec:
                return False, "KEY NO VALIDA: no existe."
            if rec.get("revoked"):
                return False, "KEY REVOCADA."
            if rec.get("expires") and now > rec["expires"]:
                return False, "KEY EXPIRADA."
            if ip:
                rec["last_ip"] = ip
                if device_id:
                    rec.setdefault("ip_by_device", {})[device_id] = ip
                    ips = rec.setdefault("ips", [])
                    if ip not in ips:
                        ips.append(ip)
            if bind and device_id:
                devices = rec.setdefault("devices", [])
                if rec.get("device_id") and rec["device_id"] not in devices:
                    devices.append(rec["device_id"])
                # One seat, whatever the record says. This service is retired
                # from the app, but it is still reachable on its own host, and
                # the old `max_devices` values (2, 3, 1000) are what made a
                # shared key work.
                limit = 1
                if device_id not in devices:
                    if len(devices) >= limit:
                        return False, f"KEY LIGADA AL LIMITE DE {limit} DISPOSITIVOS."
                    devices.append(device_id)
                rec["device_id"] = device_id
                rec["device_count"] = len(devices)
            rec["last_seen"] = now
            self.save()
        return True, "KEY VALIDA."


class Handler(BaseHTTPRequestHandler):
    server_version = "XT/1.0"

    def log_message(self, fmt, *args):
        print("[%s] %s" % (time.strftime("%H:%M:%S"), fmt % args), flush=True)

    def _send(self, code, payload):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        # The legacy server read whatever Content-Length claimed. Cap it: this
        # process is still reachable on its own host, and an unbounded read is
        # a one-request memory exhaustion.
        limit = 64 * 1024
        try:
            raw_length = self.headers.get("Content-Length") or "0"
            n = int(raw_length)
            if n < 0 or n > limit:
                return None
            raw = self.rfile.read(n) if n else b"{}"
            return json.loads(raw.decode("utf-8") or "{}")
        except (ValueError, OSError, json.JSONDecodeError):
            return None

    def _admin(self):
        token = self.headers.get("X-Admin-Token") or ""
        expected = self.server.admin or ""
        return bool(expected) and secrets.compare_digest(token, expected)

    def do_OPTIONS(self):
        self._send(200, {})

    def do_GET(self):
        path = urlparse(self.path).path
        if path == "/api/health":
            return self._send(200, {"ok": True, "keys": len(self.server.store.data["keys"])})
        if path.startswith("/api/key/"):
            # Device ids, IPs and notes live in the record; admin only.
            if not self._admin():
                return self._send(403, {"error": "forbidden"})
            key = unquote(path.rsplit("/", 1)[-1])
            rec = self.server.store.lookup(key)
            if not rec:
                return self._send(404, {"error": "not found"})
            return self._send(200, rec)
        self._send(404, {"error": "Ruta inexistente"})

    def do_POST(self):
        path = urlparse(self.path).path
        body = self._body()
        if body is None:
            return self._send(400, {"error": "JSON invalido"})
        if path == "/api/validate":
            key = str(body.get("key") or body.get("license") or "").strip()
            key = key.strip("\"'`\u2018\u2019\u201c\u201d ")
            device = str(
                body.get("device_id")
                or body.get("deviceId")
                or body.get("identifierForVendor")
                or body.get("vendor_id")
                or body.get("udid")
                or ""
            ).strip()
            ip = (
                self.headers.get("CF-Connecting-IP")
                or (self.headers.get("X-Forwarded-For") or "").split(",")[0].strip()
                or self.client_address[0]
            )
            ok, msg = self.server.store.validate(
                key, device, bind=self.server.bind_device, ip=ip
            )
            print(
                f"[validate] ip={ip} key={key!r} device={device!r} ok={ok} {msg}",
                flush=True,
            )
            return self._send(
                200,
                {
                    "valid": ok,
                    "state": "valid" if ok else "invalid",
                    "message": msg,
                    "error": "" if ok else msg,
                },
            )
        if path == "/api/generate":
            if not self._admin():
                return self._send(403, {"error": "forbidden"})
            # The seat count is fixed. Accepting `max_devices` and ignoring it
            # silently is worse than saying so in the reply.
            max_devices = 1
            exact = str(body.get("key") or "").strip()
            if exact:
                try:
                    self.server.store.create_exact(
                        exact,
                        int(body.get("days", 0)),
                        str(body.get("note", "")),
                        max_devices,
                    )
                except KeyError:
                    return self._send(409, {"error": "key already exists"})
                record = self.server.store.data["keys"].get(exact) or {}
                mirror = nexium_register([(exact, record.get("expires"))])
                return self._send(
                    200,
                    {"keys": [exact], "max_devices": max(1, max_devices), "nexium": mirror},
                )
            keys = self.server.store.generate(
                int(body.get("count", 1)),
                int(body.get("days", 0)),
                str(body.get("note", "")),
                self.server.prefix,
                max_devices=max_devices,
            )
            mirror = nexium_register(
                [
                    (key, (self.server.store.data["keys"].get(key) or {}).get("expires"))
                    for key in keys
                ]
            )
            return self._send(
                200,
                {"keys": keys, "max_devices": max(1, max_devices), "nexium": mirror},
            )
        if path == "/api/unbind":
            if not self._admin():
                return self._send(403, {"error": "forbidden"})
            rec = self.server.store.lookup(str(body.get("key", "")))
            if not rec:
                return self._send(404, {"error": "not found"})
            with self.server.store.lock:
                rec["device_id"] = None
                rec["devices"] = []
                rec["device_count"] = 0
                rec["ip_by_device"] = {}
                rec["ips"] = []
                rec["last_ip"] = None
                self.server.store.save()
            return self._send(200, {"unbound": True})
        if path == "/api/revoke":
            if not self._admin():
                return self._send(403, {"error": "forbidden"})
            rec = self.server.store.lookup(str(body.get("key", "")))
            if not rec:
                return self._send(404, {"error": "not found"})
            with self.server.store.lock:
                rec["revoked"] = True
                self.server.store.save()
            return self._send(200, {"revoked": True})
        self._send(404, {"error": "Ruta inexistente"})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=int(os.environ.get("PORT", "8080")))
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--admin", default=os.environ.get("ADMIN_TOKEN", ""))
    ap.add_argument("--db", default=os.environ.get("DB_PATH", "keys.json"))
    ap.add_argument(
        "--prefix",
        default=os.environ.get("KEY_PREFIX", "Cracked by:@jvztxn-"),
        help="text every generated key starts with",
    )
    ap.add_argument("--no-bind", action="store_true")
    ap.add_argument("--nexium-admin", default=os.environ.get("NEXIUM_ADMIN", ""))
    ap.add_argument(
        "--sync",
        action="store_true",
        help="mirror every stored key into the edge registry and exit",
    )
    args = ap.parse_args()

    global NEXIUM_ADMIN
    if args.nexium_admin:
        NEXIUM_ADMIN = args.nexium_admin.strip()

    store = Store(args.db)
    if args.sync:
        entries = [
            (key, record.get("expires"))
            for key, record in store.data["keys"].items()
            if not record.get("revoked")
        ]
        if not entries:
            print("no keys to sync")
            return
        for start in range(0, len(entries), 100):
            batch = entries[start:start + 100]
            result = nexium_register(batch)
            print(f"sync {start + 1}-{start + len(batch)}: {result}")
        return

    admin = args.admin or secrets.token_urlsafe(18)
    srv = ThreadingHTTPServer((args.host, args.port), Handler)
    srv.store = store
    srv.admin = admin
    srv.prefix = args.prefix
    srv.bind_device = not args.no_bind
    print(f"listening on http://{args.host}:{args.port}")
    print(f"admin token: {admin}")
    print(f"key prefix: {args.prefix}")
    print(f"keys db: {os.path.abspath(args.db)}")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
