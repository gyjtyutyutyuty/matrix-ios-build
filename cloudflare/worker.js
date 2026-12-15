/**
 * XITER SHOP licence and patch feed.
 *
 * v1 keeps the original key API. v2 adds:
 *   - HMAC-SHA256 request signing (X-Xiter-Auth)
 *   - a Secure Enclave device proof (X-Xiter-Key / X-Xiter-Proof)
 *   - nonce replay protection and per-IP rate limits
 *   - ECDSA P-256 signed responses (X-Xiter-Sig)
 *   - short-lived session tokens
 *   - a signed patch feed served from feed.json
 *
 * Routes
 *   GET  /api/health
 *   GET  /api/stats
 *   POST /api/validate                     v1, unsigned
 *   GET  /api/v2/health
 *   GET  /api/v2/feed                      signed
 *   POST /api/v2/validate                  signed
 *   POST /api/v2/patches                   signed + bearer token
 *   POST /api/v2/session                   signed
 *   POST /api/generate|revoke|unbind|import|unbind-device   admin
 *   GET  /api/export|devices|key/<key>                        admin
 */

import feedData from "./feed.json";

const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
const encoder = new TextEncoder();

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "*",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS"
};

function json(code, payload) {
  return new Response(JSON.stringify(payload), {
    status: code,
    headers: { "Content-Type": "application/json; charset=utf-8", ...CORS }
  });
}

/**
 * Serve one repository artifact from the PATCHES_KV namespace.
 * The app only accepts https URLs, so these never leave the worker.
 */
async function kvBlob(env, key, type, maxAge) {
  const ns = env.PATCHES_KV;
  if (!ns) return json(500, { error: "PATCHES_KV no configurado" });
  const body = await ns.get(key, "arrayBuffer");
  if (!body) return json(404, { error: "artifact no encontrado", key });
  const headers = {
    "Content-Type": type,
    "Content-Length": String(body.byteLength),
    ...CORS
  };
  if (maxAge > 0) headers["Cache-Control"] = `public, max-age=${maxAge}`;
  return new Response(body, { status: 200, headers });
}

function newKey(prefix, groups = 3, size = 5) {
  const body = [];
  const buffer = new Uint8Array(size);
  for (let group = 0; group < groups; group += 1) {
    crypto.getRandomValues(buffer);
    let part = "";
    for (let index = 0; index < size; index += 1) {
      part += ALPHABET[buffer[index] & 31];
    }
    body.push(part);
  }
  return prefix + body.join("-");
}

function canon(value) {
  return String(value)
    .toLowerCase()
    .replace(/^["'`\u2018\u2019\u201c\u201d\s]+|["'`\u2018\u2019\u201c\u201d\s]+$/g, "")
    .replace(/[?#].*$/, "")
    .replace(/^https?:\/\//, "")
    .replace(/^www\./, "")
    .replace(/^(t\.me|telegram\.me|telegram\.dog)\//, "")
    .replace(/^@/, "")
    .replace(/\/+$/, "")
    .replace(/[\s\-_.]/g, "");
}

function lookup(db, key) {
  if (Object.prototype.hasOwnProperty.call(db.keys, key)) return db.keys[key];
  const needle = canon(key);
  if (!needle) return null;
  for (const [stored, record] of Object.entries(db.keys)) {
    if (canon(stored) === needle) return record;
  }
  if (needle.length >= 8) {
    for (const [stored, record] of Object.entries(db.keys)) {
      const candidate = canon(stored);
      if (candidate.endsWith(needle) || needle.endsWith(candidate)) return record;
    }
  }
  return null;
}

function blankKey(key, days, note, maxDevices) {
  const now = Math.floor(Date.now() / 1000);
  return {
    key,
    created: now,
    expires: days > 0 ? now + days * 86400 : null,
    revoked: false,
    device_id: null,
    devices: [],
    device_count: 0,
    max_devices: Math.max(1, maxDevices | 0),
    note,
    last_seen: null
  };
}

function validateKey(db, key, device, bind, ip, geo) {
  const record = lookup(db, key);
  const now = Math.floor(Date.now() / 1000);
  if (!record) return [false, "KEY NO VALIDA: no existe.", null];
  if (record.revoked) return [false, "KEY REVOCADA.", record];
  if (record.expires && now > record.expires) return [false, "KEY EXPIRADA.", record];

  if (ip) {
    record.last_ip = ip;
    if (device) {
      record.ip_by_device = record.ip_by_device || {};
      record.ip_by_device[device] = ip;
      record.ips = record.ips || [];
      if (!record.ips.includes(ip)) record.ips.push(ip);
      if (geo) {
        record.geo_by_device = record.geo_by_device || {};
        record.geo_by_device[device] = geo;
      }
    }
  }

  if (bind && device) {
    record.devices = record.devices || [];
    if (record.device_id && !record.devices.includes(record.device_id)) {
      record.devices.push(record.device_id);
    }
    const limit = Number(record.max_devices || 1);
    if (!record.devices.includes(device)) {
      if (record.devices.length >= limit) {
        record.last_seen = now;
        return [false, `KEY LIGADA AL LIMITE DE ${limit} DISPOSITIVOS.`, record];
      }
      record.devices.push(device);
    }
    record.device_id = device;
    record.device_count = record.devices.length;
  }

  record.last_seen = now;
  return [true, "KEY VALIDA.", record];
}

async function sha256hex(bytes) {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function hexOf(buffer) {
  return [...new Uint8Array(buffer)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function base64Of(buffer) {
  return btoa(String.fromCharCode(...new Uint8Array(buffer)));
}

function bytesOf(base64) {
  return Uint8Array.from(atob(base64), (character) => character.charCodeAt(0));
}

function equalString(left, right) {
  if (typeof left !== "string" || typeof right !== "string") return false;
  if (left.length !== right.length) return false;
  let diff = 0;
  for (let index = 0; index < left.length; index += 1) {
    diff |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return diff === 0;
}

function randomHex(count) {
  const bytes = new Uint8Array(count);
  crypto.getRandomValues(bytes);
  return hexOf(bytes);
}

function validDevice(device) {
  return typeof device === "string" && /^[a-f0-9]{32}$/i.test(device);
}

function sessionExpiry(record) {
  if (!record || !record.expires) return null;
  return new Date(record.expires * 1000).toISOString();
}

function keyHint(key) {
  return String(key).slice(-10);
}

function isoDay(offsetDays = 0) {
  const date = new Date(Date.now() + offsetDays * 86400_000);
  return date.toISOString().slice(0, 10);
}

export class KeyStore {
  constructor(state, env) {
    this.state = state;
    this.env = env;
    this.db = null;
    this.hits = new Map();
  }

  async load() {
    if (this.db === null) {
      this.db = (await this.state.storage.get("db")) || { keys: {} };
      this.db.keys = this.db.keys || {};
      this.db.sessions = this.db.sessions || {};
      this.db.jobs = this.db.jobs || [];
      this.db.events = this.db.events || [];
      this.db.nonces = this.db.nonces || {};
      this.db.deviceKeys = this.db.deviceKeys || {};
    }
    return this.db;
  }

  async save() {
    await this.state.storage.put("db", this.db);
  }

  prune() {
    const now = Date.now();
    for (const [key, entry] of this.hits) {
      if (now - entry.start > 120_000) this.hits.delete(key);
    }
  }

  rateLimit(ip, bucket, limit) {
    const key = `${ip}|${bucket}`;
    const now = Date.now();
    let entry = this.hits.get(key);
    if (!entry || now - entry.start > 60_000) {
      entry = { start: now, count: 0 };
    }
    entry.count += 1;
    this.hits.set(key, entry);
    return entry.count <= limit;
  }

  trimNonces() {
    const nonces = this.db.nonces;
    const entries = Object.entries(nonces);
    if (entries.length <= 5000) return;
    entries.sort((a, b) => a[1] - b[1]);
    for (const [nonce] of entries.slice(0, entries.length - 4000)) {
      delete nonces[nonce];
    }
  }

  trimSessions() {
    const now = Math.floor(Date.now() / 1000);
    for (const [token, session] of Object.entries(this.db.sessions)) {
      if (!session || session.expires <= now) delete this.db.sessions[token];
    }
  }

  record(kind, key, device) {
    this.db.events.push({
      kind,
      key: String(key || "").slice(0, 48),
      device: device || "",
      at: Math.floor(Date.now() / 1000)
    });
    if (this.db.events.length > 5000) {
      this.db.events = this.db.events.slice(-4000);
    }
  }

  issueSession(key, device) {
    this.trimSessions();
    const token = randomHex(32);
    const expires = Math.floor(Date.now() / 1000) + 7 * 86400;
    this.db.sessions[token] = { key, device, expires };
    const tokens = Object.keys(this.db.sessions);
    if (tokens.length > 5000) {
      for (const stale of tokens.slice(0, tokens.length - 4000)) {
        delete this.db.sessions[stale];
      }
    }
    return token;
  }

  async signBody(body, nonce, timestamp) {
    const raw = this.env.SIGNING_KEY_JWK;
    if (!raw) return "";
    const key = await crypto.subtle.importKey(
      "jwk",
      JSON.parse(raw),
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"]
    );
    const digest = await sha256hex(encoder.encode(body));
    const signature = await crypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      key,
      encoder.encode(`${nonce}.${timestamp}.${digest}`)
    );
    return base64Of(signature);
  }

  async v2Json(payload, status, nonce, timestamp, extra = {}) {
    const body = JSON.stringify(payload);
    const headers = {
      "Content-Type": "application/json; charset=utf-8",
      ...CORS,
      ...extra
    };
    if (nonce && timestamp) {
      const signature = await this.signBody(body, nonce, timestamp);
      if (signature) headers["X-Xiter-Sig"] = signature;
    }
    return new Response(body, { status, headers });
  }

  async authV2(request, rawBody, path, device) {
    const headers = request.headers;
    const nonce = headers.get("X-Xiter-Nonce") || "";
    const timestamp = headers.get("X-Xiter-Ts") || "";
    const auth = headers.get("X-Xiter-Auth") || "";
    const keyBase64 = headers.get("X-Xiter-Key") || "";
    const proof = headers.get("X-Xiter-Proof") || "";
    const context = { nonce, timestamp };

    if (!nonce || !timestamp || !auth || !device) {
      return { ok: false, status: 401, error: "firma incompleta", ...context };
    }
    if (!/^[0-9a-f]{32}$/.test(nonce)) {
      return { ok: false, status: 401, error: "nonce inválido", ...context };
    }
    const now = Math.floor(Date.now() / 1000);
    if (!/^\d{10}$/.test(timestamp) || Math.abs(now - Number(timestamp)) > 300) {
      return { ok: false, status: 401, error: "timestamp fuera de ventana", ...context };
    }
    if (this.db.nonces[nonce]) {
      return { ok: false, status: 409, error: "nonce repetido", ...context };
    }
    if (!validDevice(device)) {
      return { ok: false, status: 401, error: "device id inválido", ...context };
    }
    if (!this.env.CLIENT_SECRET) {
      return { ok: false, status: 503, error: "CLIENT_SECRET no configurado", ...context };
    }

    const digest = await sha256hex(encoder.encode(rawBody));
    const canonical = [
      request.method.toUpperCase(),
      path,
      nonce,
      timestamp,
      digest,
      device
    ].join("\n");

    const secret = this.env.CLIENT_SECRET;
    const secretBytes = /^[0-9a-f]{64}$/i.test(secret)
      ? Uint8Array.from(secret.match(/../g).map((pair) => parseInt(pair, 16)))
      : encoder.encode(secret);
    const hmacKey = await crypto.subtle.importKey(
      "raw",
      secretBytes,
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"]
    );
    const expected = hexOf(
      await crypto.subtle.sign("HMAC", hmacKey, encoder.encode(canonical))
    );
    if (!equalString(expected, auth)) {
      return { ok: false, status: 401, error: "HMAC inválido", ...context };
    }

    if (!keyBase64 || !proof) {
      return { ok: false, status: 401, error: "prueba de dispositivo ausente", ...context };
    }
    let deviceOk = false;
    try {
      const publicKey = await crypto.subtle.importKey(
        "raw",
        bytesOf(keyBase64),
        { name: "ECDSA", namedCurve: "P-256" },
        false,
        ["verify"]
      );
      deviceOk = await crypto.subtle.verify(
        { name: "ECDSA", hash: "SHA-256" },
        publicKey,
        bytesOf(proof),
        encoder.encode(`${canonical}\n${keyBase64}`)
      );
    } catch {
      deviceOk = false;
    }
    if (!deviceOk) {
      return { ok: false, status: 401, error: "prueba de dispositivo inválida", ...context };
    }

    const bound = this.db.deviceKeys[device];
    if (bound && bound !== keyBase64) {
      return { ok: false, status: 403, error: "dispositivo re-ligado", ...context };
    }
    if (!bound) {
      this.db.deviceKeys[device] = keyBase64;
    }

    this.db.nonces[nonce] = now;
    this.trimNonces();
    return { ok: true, nonce, timestamp, canonical };
  }

  async fetch(request) {
    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === "OPTIONS") return json(200, {});

    const db = await this.load();
    const env = this.env;
    const admin = env.ADMIN_TOKEN || "";
    const prefix = env.KEY_PREFIX || "Cracked by:@jvztxn-";
    const bindDevice = (env.BIND_DEVICE || "1") !== "0";
    const isAdmin = Boolean(admin) && request.headers.get("X-Admin-Token") === admin;
    const count = Object.keys(db.keys).length;
    const ip =
      request.headers.get("CF-Connecting-IP") ||
      (request.headers.get("X-Forwarded-For") || "").split(",")[0].trim() ||
      "0.0.0.0";
    const geo = {
      city: request.cf?.city || null,
      region: request.cf?.region || null,
      postal: request.cf?.postalCode || null,
      country: request.cf?.country || null,
      asn: request.cf?.asn || null,
      org: request.cf?.asOrganization || null,
      tz: request.cf?.timezone || null
    };

    this.prune();
    const rawBody = request.method === "POST" ? await request.text() : "";
    let data = null;
    if (rawBody) {
      try {
        data = JSON.parse(rawBody);
      } catch {
        return json(400, { error: "JSON invalido" });
      }
    }

    if (path === "/") {
      return json(200, { service: "xt-keys", ok: true, keys: count, feed: feedData.count });
    }
    if (path === "/api/health" || path === "/api/v2/health") {
      return json(200, {
        ok: true,
        service: "xt-keys",
        build: env.BUILD || "2",
        keys: count,
        feed: feedData.count,
        v2: true,
        signing: Boolean(env.SIGNING_KEY_JWK),
        time: new Date().toISOString()
      });
    }

    // ---- patch repository (served to the 3105 marketplace) ----------------
    // The app fetches a sources.json, then repo.json, then each package and
    // its icon. All of it lives in KV so the vendor server is never touched.
    if (path === "/repo" || path === "/repo/" || path === "/repo/repo.json" || path === "/repo.json") {
      return kvBlob(env, "repo.json", "application/json; charset=utf-8", 60);
    }
    if (path === "/repo/sources.json" || path === "/sources.json" ||
        path === "/repo/catalog/3105/sources.json") {
      return kvBlob(env, "sources.json", "application/json; charset=utf-8", 60);
    }
    if (path.startsWith("/repo/assets/")) {
      const asset = path.slice("/repo/assets/".length);
      if (!/^[a-zA-Z0-9._-]+$/.test(asset)) return json(404, { error: "artifact invalido" });
      return kvBlob(env, "assets/" + asset, "image/png", 86400);
    }
    if (path.startsWith("/repo/pkg/")) {
      const pkg = path.slice("/repo/pkg/".length);
      if (!/^[a-z0-9-]+\.3105$/.test(pkg)) return json(404, { error: "paquete invalido" });
      return kvBlob(env, "pkg/" + pkg, "application/octet-stream", 86400);
    }
    if (path === "/ipa/xt3105-9.ipa") {
      return kvBlob(env, "ipa/xt3105-9.ipa", "application/octet-stream", 3600);
    }
    if (path.startsWith("/ipa/")) {
      const file = path.slice("/ipa/".length);
      if (!/^[A-Za-z0-9._-]+$/.test(file)) return json(404, { error: "archivo invalido" });
      const type = file.endsWith(".zip") ? "application/zip" : "application/octet-stream";
      return kvBlob(env, "ipa/" + file, type, 3600);
    }
    // fallback paths in case a build asks the private catalog for its list
    if (path.includes("catalog") && (request.method === "GET" || request.method === "POST")) {
      return kvBlob(env, "repo.json", "application/json; charset=utf-8", 0);
    }

    if (path.startsWith("/api/v2/")) {
      const device = (request.headers.get("X-Xiter-Device") || "").trim();
      const auth = await this.authV2(request, rawBody, path, device);
      if (!auth.ok) {
        return this.v2Json(
          { error: auth.error, valid: false },
          auth.status || 401,
          auth.nonce,
          auth.timestamp
        );
      }
      if (!this.rateLimit(ip, path, path === "/api/v2/feed" ? 120 : 30)) {
        return this.v2Json(
          { error: "rate_limited" },
          429,
          auth.nonce,
          auth.timestamp
        );
      }

      if (path === "/api/v2/feed" && request.method === "GET") {
        return this.v2Json(
          {
            ...feedData,
            project: feedData.project,
            count: feedData.count,
            generated: feedData.generated,
            packages: feedData.packages
          },
          200,
          auth.nonce,
          auth.timestamp
        );
      }

      if (path === "/api/v2/validate" && request.method === "POST") {
        // Retired with v1. A random hex token counts as "unsigned" on the
        // client, and shipped builds accepted unsigned tokens, so this route
        // was still a way to open the deck with a shared key.
        return this.v2Json(
          {
            valid: false,
            state: "deprecated",
            message: "SERVICIO ANTIGUO RETIRADO · PIDE UNA CLAVE NUEVA",
            error: "deprecated",
            token: ""
          },
          410,
          auth.nonce,
          auth.timestamp
        );
      }

      if (path === "/api/v2/session" && request.method === "POST") {
        // Retired: the old store cannot see a bot revoke or a one-seat rule.
        // Answering "valid" here kept a cracked build alive until its token
        // expired; the guard's `/api/session` is the only live check now.
        return this.v2Json(
          {
            valid: false,
            state: "deprecated",
            message: "SERVICIO ANTIGUO RETIRADO · PIDE UNA CLAVE NUEVA",
            error: "deprecated",
            token: ""
          },
          410,
          auth.nonce,
          auth.timestamp
        );
      }

      if (path === "/api/v2/patches" && request.method === "POST") {
        // Same reason as `/api/v2/session`: no job is accepted from a build
        // whose licence this store cannot re-check.
        return this.v2Json({ accepted: false, error: "deprecated" }, 410, auth.nonce, auth.timestamp);
      }

      return this.v2Json({ error: "Ruta inexistente" }, 404, auth.nonce, auth.timestamp);
    }

    if (request.method === "GET") {
      if (path === "/api/stats") {
        const now = Math.floor(Date.now() / 1000);
        const active = Object.values(db.keys).filter(
          (record) => !record.revoked && (!record.expires || record.expires > now)
        ).length;
        const devices = new Set();
        for (const record of Object.values(db.keys)) {
          for (const device of record.devices || []) devices.add(device);
        }
        const days = [];
        for (let offset = -13; offset <= 0; offset += 1) {
          const day = isoDay(offset);
          const total = db.events.filter(
            (event) => event.kind === "validate" && new Date(event.at * 1000).toISOString().slice(0, 10) === day
          ).length;
          days.push({ day, count: total });
        }
        return json(200, {
          kpis: [
            { label: "ACTIVE KEYS", value: active, note: "licencias" },
            { label: "DEVICES", value: devices.size, note: "ligados" },
            { label: "FEED", value: feedData.count, note: "paquetes" },
            { label: "TOTAL", value: count, note: "claves" }
          ],
          series: days,
          totals: { active, today: days[days.length - 1].count, releases: feedData.count, downloads: count }
        });
      }
      if (path === "/api/export") {
        if (!isAdmin) return json(403, { error: "forbidden" });
        return json(200, db);
      }
      if (path === "/api/devices") {
        if (!isAdmin) return json(403, { error: "forbidden" });
        const rows = [];
        for (const [key, record] of Object.entries(db.keys)) {
          const byDevice = record.ip_by_device || {};
          const geoBy = record.geo_by_device || {};
          for (const [device, deviceIp] of Object.entries(byDevice)) {
            rows.push({ key, device, ip: deviceIp, geo: geoBy[device] || null, last_seen: record.last_seen });
          }
          for (const device of record.devices || []) {
            if (!byDevice[device]) {
              rows.push({ key, device, ip: null, geo: geoBy[device] || null, last_seen: record.last_seen });
            }
          }
        }
        return json(200, { devices: rows });
      }
      if (path.startsWith("/api/key/")) {
        // The record carries every device id and IP tied to the key. It used to
        // answer for anyone who guessed a key string; admin only now.
        if (!isAdmin) return json(403, { error: "forbidden" });
        const key = decodeURIComponent(path.slice("/api/key/".length));
        const record = lookup(db, key);
        if (!record) return json(404, { error: "not found" });
        return json(200, record);
      }
      return json(404, { error: "Ruta inexistente" });
    }

    if (request.method !== "POST") return json(405, { error: "method" });
    if (!data) return json(400, { error: "JSON invalido" });

    if (path === "/api/validate") {
      // v1 is retired. This route handed a working session to any key on any
      // number of devices, which is exactly the hole every cracked build used:
      // enter one shared key, get a token, keep it forever. The app now refuses
      // unsigned tokens and the guard is the only issuer.
      return json(410, {
        valid: false,
        state: "deprecated",
        message: "SERVICIO ANTIGUO RETIRADO · PIDE UNA CLAVE NUEVA",
        error: "deprecated",
        token: "",
      });
    }

    if (path === "/api/generate") {
      if (!isAdmin) return json(403, { error: "forbidden" });
      let maxDevices = parseInt(data.max_devices ?? data.devices ?? 1, 10);
      if (!Number.isFinite(maxDevices)) maxDevices = 1;
      const exact = String(data.key || "").trim();
      if (exact) {
        if (Object.prototype.hasOwnProperty.call(db.keys, exact)) {
          return json(409, { error: "key already exists" });
        }
        db.keys[exact] = blankKey(
          exact,
          parseInt(data.days ?? 0, 10) || 0,
          String(data.note || ""),
          maxDevices
        );
        await this.save();
        return json(200, { keys: [exact], max_devices: Math.max(1, maxDevices) });
      }
      let total = parseInt(data.count ?? 1, 10) || 1;
      total = Math.max(1, Math.min(total, 500));
      const days = parseInt(data.days ?? 0, 10) || 0;
      const note = String(data.note || "");
      const out = [];
      for (let index = 0; index < total; index += 1) {
        let key = newKey(prefix);
        while (db.keys[key]) key = newKey(prefix);
        db.keys[key] = blankKey(key, days, note, maxDevices);
        out.push(key);
      }
      await this.save();
      return json(200, { keys: out, max_devices: Math.max(1, maxDevices) });
    }

    if (path === "/api/unbind") {
      if (!isAdmin) return json(403, { error: "forbidden" });
      const record = lookup(db, String(data.key || ""));
      if (!record) return json(404, { error: "not found" });
      record.device_id = null;
      record.devices = [];
      record.device_count = 0;
      record.ip_by_device = {};
      record.geo_by_device = {};
      record.ips = [];
      record.last_ip = null;
      await this.save();
      return json(200, { unbound: true });
    }

    if (path === "/api/unbind-device") {
      if (!isAdmin) return json(403, { error: "forbidden" });
      const record = lookup(db, String(data.key || ""));
      if (!record) return json(404, { error: "not found" });
      const device = String(data.device || data.device_id || "");
      if (!device) return json(400, { error: "device required" });
      record.devices = (record.devices || []).filter((value) => value !== device);
      if (record.device_id === device) record.device_id = record.devices[0] || null;
      record.device_count = record.devices.length;
      if (record.ip_by_device) delete record.ip_by_device[device];
      if (record.geo_by_device) delete record.geo_by_device[device];
      record.ips = Object.values(record.ip_by_device || {});
      delete db.deviceKeys[device];
      await this.save();
      return json(200, { unbound: true, device, device_count: record.device_count });
    }

    if (path === "/api/revoke") {
      if (!isAdmin) return json(403, { error: "forbidden" });
      const record = db.keys[String(data.key || "")];
      if (!record) return json(404, { error: "not found" });
      record.revoked = true;
      await this.save();
      return json(200, { revoked: true });
    }

    if (path === "/api/import") {
      if (!isAdmin) return json(403, { error: "forbidden" });
      const incoming = data.keys && typeof data.keys === "object" ? data.keys : data;
      let added = 0;
      for (const [key, record] of Object.entries(incoming)) {
        if (!record || typeof record !== "object" || !("max_devices" in record || "created" in record)) {
          continue;
        }
        db.keys[key] = { ...record, key };
        added += 1;
      }
      await this.save();
      return json(200, { imported: added, keys: Object.keys(db.keys).length });
    }

    return json(404, { error: "Ruta inexistente" });
  }
}

export default {
  async fetch(request, env) {
    const id = env.STORE.idFromName("main");
    return env.STORE.get(id).fetch(request);
  }
};
