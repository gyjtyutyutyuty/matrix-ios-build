/**
 * NEXIUM edge API — Cloudflare Worker.
 *
 * Replaces the Python license server for production:
 *   - Ed25519 license tokens bound to a device fingerprint
 *   - HMAC-signed request/response envelopes (same derivation as the app)
 *   - KV-backed license registry and a live content feed
 *   - two decoy /api/v1 routes that look primary and are useless
 *
 * Deploy:
 *   wrangler kv namespace create LICENSES
 *   wrangler kv namespace create DEVICES
 *   wrangler kv namespace create FEED
 *   wrangler secret put LICENSE_PRIVATE_KEY   # PKCS8 DER, base64
 *   wrangler secret put FEED_ADMIN_TOKEN
 *   wrangler secret put UPSTREAM_KEY          # optional player proxy
 *   wrangler deploy
 *
 * Update the feed without touching code:
 *   curl -X POST https://<worker>/api/v2/feed \
 *     -H "X-Nexium-Admin: $FEED_ADMIN_TOKEN" \
 *     -H "Content-Type: application/json" \
 *     --data @feed.json
 */

const DEMO_KEY = "NEXM-DEMO-2026-0001";
const DEMO_DAYS = 90;
const RENEW_DAYS = 30;
const RENEW_WINDOW = 7 * 86400;
const NONCE_WINDOW = 600;
const CLOCK_SKEW = 300;
const MAX_FAILURES = 12;
const FAILURE_WINDOW = 900;

const PLANS = {
  EXTERNAL: ["panel", "store", "stats", "social", "tutorials", "patches"],
};

// Key + UDID are the binding pair. The app cannot read the hardware UDID
// without MDM, so it sends the identifierForVendor UUID or a value the user
// pasted; the shape check accepts both UUIDs and the 24/40 hex forms.
const UDID_RE = /^[A-Za-z0-9-]{8,64}$/;
const KEY_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MINT_MAX_DAYS = 3650;
const KEY_SHAPE = /^NEXM-[A-Z0-9]{4,6}-[A-Z0-9]{4,6}-[A-Z0-9]{4,6}$/;

// The Telegram channel that hands keys to resellers mints them in the Global
// Key Control worker. Those keys never land in this Worker's KV, so a miss is
// resolved there before the request is refused. `nexium` is the project slug;
// anything else is a key for another product and stays rejected.
const GLOBAL_ORIGIN = "https://jvztxnx-global-control.burgoajustin.workers.dev";
const GLOBAL_PROJECT = "nexium";
const GLOBAL_CACHE_TTL = 120;
const GLOBAL_NEGATIVE_TTL = 30;
const GLOBAL_TIMEOUT_MS = 7000;

// TryStore aim packages, imported into NEXIUM. The id is stable; the file is
// what the client writes to disk after verifying the feed hash.
const PATCH_FILES = {
  "head": "head.NEXIUM",
  "neck": "neck.NEXIUM",
  "drag": "drag.NEXIUM",
  "pecho": "pecho.NEXIUM",
  "antena-balas": "antena-balas.NEXIUM",
  "antena-cuello": "antena-cuello.NEXIUM",
  "antena-drag": "antena-drag.NEXIUM",
  "antena-pecho": "antena-pecho.NEXIUM",
  "pecho3105": "pecho3105.NEXIUM",
  "cuello3105": "cuello3105.NEXIUM",
  "cuello-drag": "cuello-drag.NEXIUM",
  "holo-blue": "holo-blue.NEXIUM",
};

const PEPPER = new Uint8Array([
  0x9c, 0x1f, 0x44, 0xa2, 0x0b, 0x76, 0xd5, 0x38,
  0xee, 0x51, 0x27, 0xb9, 0x63, 0x0a, 0xf4, 0x8d,
  0x12, 0xc7, 0x5b, 0x93, 0x2e, 0x68, 0xab, 0x05,
  0x71, 0xdd, 0x3c, 0x86, 0x9f, 0x40, 0x7a, 0xe1,
]);

const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

// ---------------------------------------------------------------------------
// encoding

function b64u(bytes) {
  let binary = "";
  const view = new Uint8Array(bytes);
  for (let i = 0; i < view.length; i += 1) binary += String.fromCharCode(view[i]);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function b64uDecode(text) {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/");
  const binary = atob(padded + "=".repeat((4 - (padded.length % 4)) % 4));
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) out[i] = binary.charCodeAt(i);
  return out;
}

function b64Decode(text) {
  const binary = atob(text);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) out[i] = binary.charCodeAt(i);
  return out;
}

function hex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256Hex(bytes) {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return hex(digest);
}

function utf8(text) {
  return textEncoder.encode(text);
}

/** Sorted keys, no whitespace. Same bytes the Swift client signs. */
function canonicalJSON(value) {
  if (Array.isArray(value)) {
    return "[" + value.map(canonicalJSON).join(",") + "]";
  }
  if (value && typeof value === "object") {
    const keys = Object.keys(value).sort();
    return "{" + keys.map((key) => JSON.stringify(key) + ":" + canonicalJSON(value[key])).join(",") + "}";
  }
  return JSON.stringify(value);
}

function timingSafeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a[i] ^ b[i];
  return diff === 0;
}

async function hmac(keyBytes, messageBytes) {
  const key = await crypto.subtle.importKey("raw", keyBytes, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, messageBytes));
}

async function deriveKey(device, licenseKey) {
  const ikm = utf8(`${device}|${licenseKey.toUpperCase()}`);
  const base = await crypto.subtle.importKey("raw", ikm, "HKDF", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "HKDF", hash: "SHA-256", salt: PEPPER, info: utf8("nexium.request.v2") },
    base,
    256,
  );
  return new Uint8Array(bits);
}

let signingKeyPromise = null;
function signingKey(env) {
  if (!signingKeyPromise) {
    signingKeyPromise = crypto.subtle.importKey(
      "pkcs8",
      b64Decode(env.LICENSE_PRIVATE_KEY),
      { name: "Ed25519" },
      false,
      ["sign"],
    );
  }
  return signingKeyPromise;
}

let decoyKeyPromise = null;
function decoyKey() {
  if (!decoyKeyPromise) {
    decoyKeyPromise = crypto.subtle.generateKey({ name: "Ed25519" }, false, ["sign", "verify"]);
  }
  return decoyKeyPromise;
}

// ---------------------------------------------------------------------------
// responses

function jsonResponse(status, body, extra = {}) {
  return new Response(body, {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      "Referrer-Policy": "no-referrer",
      ...extra,
    },
  });
}

async function envelope(status, payload, { message, nonce, signKey } = {}) {
  const body = {
    ok: status < 400,
    nonce: nonce || b64u(crypto.getRandomValues(new Uint8Array(12))),
    signed_at: Math.floor(Date.now() / 1000),
  };
  if (message) body.message = message;
  if (payload !== undefined && payload !== null) body.data = payload;

  const raw = utf8(JSON.stringify(body));
  const extra = {};
  if (signKey) {
    extra["X-Nexium-Sig"] = b64u(await hmac(signKey, raw));
  }
  return jsonResponse(status, raw, extra);
}

// ---------------------------------------------------------------------------
// storage

async function readLicense(env, key) {
  const raw = await env.LICENSES.get(`k:${key}`, "json");
  if (raw) return raw;
  if (key === DEMO_KEY) {
    const now = Math.floor(Date.now() / 1000);
    const seed = {
      plan: "EXTERNAL",
      device: null,
      issued: now,
      expires: now + DEMO_DAYS * 86400,
      revoked: false,
    };
    await env.LICENSES.put(`k:${key}`, JSON.stringify(seed));
    return seed;
  }
  return null;
}

async function writeLicense(env, key, entry, previousDevice) {
  await env.LICENSES.put(`k:${key}`, JSON.stringify(entry));
  if (previousDevice && previousDevice !== entry.device) {
    await env.DEVICES.delete(`d:${previousDevice}`);
  }
  if (entry.device) {
    await env.DEVICES.put(`d:${entry.device}`, key);
  }
}

/// Asks Global Key Control whether a key exists, and what it is worth. The
/// answer is cached in KV so one activation cannot turn into a resolve storm;
/// negatives get a shorter TTL so a fresh key is picked up quickly.
async function resolveGlobalKey(env, key) {
  const cacheKey = `g:${key}`;
  const cached = await env.LICENSES.get(cacheKey, "json");
  if (cached) return cached;

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), GLOBAL_TIMEOUT_MS);
  let payload = null;
  try {
    const init = {
      method: "POST",
      headers: { "Content-Type": "application/json", "User-Agent": "nexium-edge/1" },
      body: JSON.stringify({ key, projectId: GLOBAL_PROJECT }),
      signal: controller.signal,
    };
    const response = env.GLOBAL_KEYS
      ? await env.GLOBAL_KEYS.fetch(new Request("https://global.internal/api/v1/keys/resolve", init))
      : await fetch(`${GLOBAL_ORIGIN}/api/v1/keys/resolve`, init);
    const text = await response.text();
    try {
      payload = JSON.parse(text);
    } catch {
      payload = null;
    }
    // A 429 or a 5xx still carries a JSON body; keep the outcome it names so
    // the client can tell "wrong key" from "try again in a minute".
    if (!payload) payload = { valid: false, outcome: response.ok ? "invalid" : `http_${response.status}` };
  } catch {
    payload = { valid: false, outcome: "unreachable" };
  } finally {
    clearTimeout(timer);
  }

  const result = payload && typeof payload === "object" ? payload : { valid: false, outcome: "unreachable" };
  const ttl = result.valid ? GLOBAL_CACHE_TTL : GLOBAL_NEGATIVE_TTL;
  try {
    await env.LICENSES.put(cacheKey, JSON.stringify(result), { expirationTtl: ttl });
  } catch {
    // A cache failure must not break the answer that was just fetched.
  }
  return result;
}

/// Copies an active global key into the local registry so the existing
/// activate/verify/release flow owns the device binding. The expiry is the
/// global one; `globalId` keeps the record traceable back to its origin.
async function adoptGlobalKey(env, key, resolved) {
  if (!resolved || resolved.valid !== true) return null;
  const now = Math.floor(Date.now() / 1000);
  const expires = Math.floor(Date.parse(String(resolved.expiresAt || "")) / 1000);
  if (!Number.isFinite(expires) || expires <= now) return null;

  const entry = {
    plan: "EXTERNAL",
    device: null,
    udid: null,
    issued: now,
    expires,
    revoked: false,
    source: "global",
    globalId: Number(resolved.keyId) || 0,
    checked: now,
  };
  await writeLicense(env, key, entry, null);
  return entry;
}

async function keyForDevice(env, device) {
  return env.DEVICES.get(`d:${device}`);
}

// ---------------------------------------------------------------------------
// tokens

async function issueToken(env, key, entry, device) {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    key: key.toUpperCase(),
    device,
    udid: entry.udid || "",
    plan: entry.plan,
    iat: now,
    exp: Math.floor(entry.expires),
    jti: b64u(crypto.getRandomValues(new Uint8Array(8))),
    features: PLANS[entry.plan] || PLANS.EXTERNAL,
  };
  const body = utf8(canonicalJSON(payload));
  const signature = new Uint8Array(
    await crypto.subtle.sign({ name: "Ed25519" }, await signingKey(env), body),
  );
  return { token: `${b64u(body)}.${b64u(signature)}`, payload };
}

async function decoyToken() {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    key: DEMO_KEY,
    device: "decoy",
    udid: "decoy",
    plan: "EXTERNAL",
    iat: now,
    exp: now + 86400,
    jti: b64u(crypto.getRandomValues(new Uint8Array(8))),
    features: PLANS.EXTERNAL,
  };
  const body = utf8(canonicalJSON(payload));
  const pair = await decoyKey();
  const signature = new Uint8Array(await crypto.subtle.sign({ name: "Ed25519" }, pair.privateKey, body));
  return `${b64u(body)}.${b64u(signature)}`;
}

// ---------------------------------------------------------------------------
// request verification

async function verifyRequest(request, bodyBytes, licenseKey, env) {
  const signature = request.headers.get("X-Nexium-Sig") || "";
  const nonce = request.headers.get("X-Nexium-Nonce") || "";
  const stamp = request.headers.get("X-Nexium-Ts") || "";
  const device = request.headers.get("X-Nexium-Device") || "";
  if (!signature || !nonce || !stamp || !device) return { ok: false, device };

  const issued = Number.parseInt(stamp, 10);
  if (!Number.isFinite(issued)) return { ok: false, device };

  const now = Math.floor(Date.now() / 1000);
  if (Math.abs(now - issued) > CLOCK_SKEW) return { ok: false, device };

  const nonceKey = `n:${nonce}`;
  if (await env.LICENSES.get(nonceKey)) return { ok: false, device };
  await env.LICENSES.put(nonceKey, "1", { expirationTtl: NONCE_WINDOW });

  const url = new URL(request.url);
  const canonical = [
    request.method.toUpperCase(),
    url.pathname,
    issued,
    nonce,
    await sha256Hex(bodyBytes),
  ].join("\n");

  const expected = await hmac(await deriveKey(device, licenseKey), utf8(canonical));
  let claimed;
  try {
    claimed = b64uDecode(signature);
  } catch {
    return { ok: false, device };
  }
  return { ok: timingSafeEqual(expected, claimed), device };
}

async function failureCount(env, address) {
  const key = `f:${address}`;
  const raw = Number.parseInt((await env.LICENSES.get(key)) || "0", 10);
  const next = raw + 1;
  await env.LICENSES.put(key, String(next), { expirationTtl: FAILURE_WINDOW });
  return next;
}

async function isBlocked(env, address) {
  const raw = Number.parseInt((await env.LICENSES.get(`f:${address}`)) || "0", 10);
  return raw > MAX_FAILURES;
}

function clientAddress(request) {
  return request.headers.get("CF-Connecting-IP") || "unknown";
}

// ---------------------------------------------------------------------------
// handlers

async function handleLicense(request, env) {
  const address = clientAddress(request);
  if (await isBlocked(env, address)) {
    return envelope(429, null, { message: "Demasiados intentos. Espera quince minutos." });
  }

  const raw = new Uint8Array(await request.arrayBuffer());
  let parsed;
  try {
    parsed = JSON.parse(textDecoder.decode(raw) || "{}");
  } catch {
    return envelope(400, null, { message: "Cuerpo inválido." });
  }

  const action = String(parsed.action || "").toLowerCase();
  const key = String(parsed.key || "").toUpperCase().trim();
  const device = String(parsed.device || "").trim();
  const udid = String(parsed.udid || "").toUpperCase().trim();

  if (!key || !device) return envelope(400, null, { message: "Key y dispositivo son obligatorios." });
  if (!UDID_RE.test(udid)) {
    return envelope(400, null, { message: "UDID obligatorio: 8 a 64 caracteres alfanuméricos." });
  }
  if (!["activate", "verify", "renew", "release"].includes(action)) {
    return envelope(400, null, { message: "Acción desconocida." });
  }

  const check = await verifyRequest(request, raw, key, env);
  if (!check.ok) {
    await failureCount(env, address);
    return envelope(401, null, { message: "Firma de solicitud inválida." });
  }
  if (check.device !== device) {
    return envelope(401, null, { message: "El dispositivo no coincide con la firma." });
  }

  const mac = await deriveKey(device, key);
  let entry = await readLicense(env, key);
  if (!entry) {
    const resolved = await resolveGlobalKey(env, key);
    if (resolved.valid === true) {
      entry = await adoptGlobalKey(env, key, resolved);
    } else if (resolved.outcome === "revoked" || resolved.outcome === "frozen") {
      return envelope(403, null, { message: "Key revocada.", signKey: mac });
    } else if (resolved.outcome === "expired") {
      return envelope(403, null, { message: "Key vencida.", signKey: mac });
    } else if (resolved.outcome === "wrong_project") {
      return envelope(403, null, { message: "Esa key es de otro producto.", signKey: mac });
    } else if (resolved.outcome === "rate_limited") {
      return envelope(503, null, { message: "Demasiadas consultas. Intenta de nuevo en un minuto.", signKey: mac });
    } else if (resolved.outcome === "unreachable" || String(resolved.outcome).startsWith("http_")) {
      return envelope(503, null, { message: "No se pudo verificar la key. Intenta de nuevo.", signKey: mac });
    }
  }
  if (!entry) return envelope(404, null, { message: "Key inexistente.", signKey: mac });

  // A global key can be revoked in the panel after it was mirrored here. The
  // check runs on activate/renew at most every ten minutes; minutes cost a
  // subrequest each, and the resolve answer is itself cached for two.
  if (entry.source === "global" && (action === "activate" || action === "renew")) {
    const stamped = Math.floor(Date.now() / 1000);
    if (!entry.checked || stamped - entry.checked > 600) {
      const resolved = await resolveGlobalKey(env, key);
      if (resolved.valid === true) {
        const expires = Math.floor(Date.parse(String(resolved.expiresAt || "")) / 1000);
        if (Number.isFinite(expires) && expires > 0) entry.expires = Math.min(entry.expires, expires);
        entry.checked = stamped;
        await writeLicense(env, key, entry, entry.device);
      } else if (resolved.outcome === "revoked" || resolved.outcome === "frozen" || resolved.outcome === "expired") {
        entry.revoked = true;
        await writeLicense(env, key, entry, entry.device);
        return envelope(403, null, {
          message: resolved.outcome === "expired" ? "Key vencida." : "Key revocada.",
          signKey: mac,
        });
      }
    }
  }
  if (entry.revoked) return envelope(403, null, { message: "Key revocada.", signKey: mac });

  const now = Math.floor(Date.now() / 1000);

  if (action === "activate") {
    // The demo key is a test credential: rebinding is allowed so a reinstall or
    // a cleared keychain does not lock the sample build out.
    //
    // A sideloaded reinstall can wipe the Keychain seed that feeds the device
    // fingerprint while the phone (UDID) stays the same. Same UDID means same
    // phone, so the key rebinds instead of locking the buyer out.
    const samePhone = !entry.udid || entry.udid === udid;
    if (entry.device && entry.device !== device && key !== DEMO_KEY && !samePhone) {
      return envelope(409, null, { message: "Key activa en otro dispositivo.", signKey: mac });
    }
    if (entry.udid && entry.udid !== udid && key !== DEMO_KEY) {
      return envelope(409, null, { message: "Key ligada a otro UDID.", signKey: mac });
    }
    const previousDevice = entry.device;
    entry.device = device;
    entry.udid = udid;
    entry.issued = entry.issued || now;
    if (entry.expires <= now) entry.expires = now + DEMO_DAYS * 86400;
    await writeLicense(env, key, entry, previousDevice);
    const { token, payload } = await issueToken(env, key, entry, device);
    return envelope(200, {
      state: "active",
      token,
      key,
      udid,
      plan: entry.plan,
      expires: Math.floor(entry.expires),
      features: payload.features,
      server_time: now,
    }, { signKey: mac });
  }

  if (entry.device !== device) {
    // No device on record means the key was released or adopted from Global
    // Key Control: the signed request is proof enough to bind it here.
    // A different device with the same UDID is the same phone after a
    // reinstall changed the fingerprint: rebind and fix the device map.
    if (entry.device && !(entry.udid && entry.udid === udid)) {
      return envelope(409, null, { message: "Key activa en otro dispositivo.", signKey: mac });
    }
    const previousDevice = entry.device;
    entry.device = device;
    await writeLicense(env, key, entry, previousDevice);
  }

  if (entry.udid && entry.udid !== udid) {
    return envelope(409, null, { message: "UDID distinto al de la activación.", signKey: mac });
  }

  // Licenses minted before UDID binding adopt it on the first signed call.
  if (!entry.udid) {
    entry.udid = udid;
    await writeLicense(env, key, entry, entry.device);
  }

  if (action === "release") {
    const previousDevice = entry.device;
    entry.device = null;
    entry.udid = null;
    await writeLicense(env, key, entry, previousDevice);
    return envelope(200, {
      state: "unbound",
      key,
      plan: entry.plan,
      expires: Math.floor(entry.expires),
      features: [],
    }, { signKey: mac });
  }

  if (action === "renew") {
    if (Math.floor(entry.expires) - now > RENEW_WINDOW) {
      return envelope(409, null, {
        message: "La licencia todavía no vence. Renueva en los últimos 7 días.",
        signKey: mac,
      });
    }
    entry.expires = Math.max(now, Math.floor(entry.expires)) + RENEW_DAYS * 86400;
    await writeLicense(env, key, entry, entry.device);
    const { token, payload } = await issueToken(env, key, entry, device);
    return envelope(200, {
      state: "active",
      token,
      key,
      plan: entry.plan,
      expires: Math.floor(entry.expires),
      features: payload.features,
      server_time: now,
    }, { signKey: mac });
  }

  if (entry.expires <= now) {
    return envelope(200, {
      state: "expired",
      key,
      plan: entry.plan,
      expires: Math.floor(entry.expires),
      features: [],
    }, { signKey: mac });
  }
  const { token, payload } = await issueToken(env, key, entry, device);
  return envelope(200, {
    state: "active",
    token,
    key,
    plan: entry.plan,
    expires: Math.floor(entry.expires),
    features: payload.features,
    server_time: now,
  }, { signKey: mac });
}

async function authoriseRead(request, env) {
  const device = request.headers.get("X-Nexium-Device") || "";
  if (!device) return { ok: false };
  const key = await keyForDevice(env, device);
  if (!key) return { ok: false };
  const check = await verifyRequest(request, new Uint8Array(0), key, env);
  if (!check.ok) return { ok: false };
  const entry = await readLicense(env, key);
  if (!entry || entry.revoked) return { ok: false };
  if (Math.floor(entry.expires) <= Math.floor(Date.now() / 1000)) return { ok: false };
  return { ok: true, device, key };
}

async function handlePlayer(request, env) {
  const auth = await authoriseRead(request, env);
  if (!auth.ok) return envelope(401, null, { message: "Sesión no autorizada." });
  const mac = await deriveKey(auth.device, auth.key);

  const url = new URL(request.url);
  const uid = (url.searchParams.get("uid") || "").trim();
  const region = (url.searchParams.get("region") || "").trim().toUpperCase();
  if (!/^\d{6,12}$/.test(uid) || !/^[A-Z]{2}$/.test(region)) {
    return envelope(400, null, { message: "UID o región inválidos.", signKey: mac });
  }

  const cacheKey = `p:${uid}:${region}`;
  const cached = await env.FEED.get(cacheKey, "json");
  if (cached && Date.now() / 1000 - cached.at < 60) {
    return envelope(200, cached.payload, { signKey: mac });
  }

  try {
    const payload = await fetchPlayer(env, uid, region);
    await env.FEED.put(cacheKey, JSON.stringify({ at: Date.now() / 1000, payload }), {
      // A stats-only snapshot must not pin the nickname to null for a day.
      expirationTtl: payload.profile ? 86400 : 600,
    });
    return envelope(200, payload, { signKey: mac });
  } catch (error) {
    // Upstream throttles this Worker's egress IP. A stale snapshot is better
    // than an empty stats screen, so keep serving the last good payload.
    if (cached && cached.payload) {
      return envelope(200, cached.payload, { signKey: mac, stale: true });
    }
    return envelope(502, null, { message: `Datos no disponibles: ${error.message}`, signKey: mac });
  }
}

// The provider enforces a per-key minimum interval (2 s) across every
// endpoint. Serialise calls inside the isolate so profile and stats never
// collide with each other, which is what produced the 429s.
const UPSTREAM_MIN_INTERVAL = 2300;
let upstreamGate = Promise.resolve();
let upstreamLastAt = 0;

function upstreamSlot() {
  const run = upstreamGate.then(async () => {
    const wait = UPSTREAM_MIN_INTERVAL - (Date.now() - upstreamLastAt);
    if (wait > 0) await new Promise((resolve) => setTimeout(resolve, wait));
    upstreamLastAt = Date.now();
  });
  upstreamGate = run.catch(() => {});
  return run;
}

async function upstream(env, path, params) {
  await upstreamSlot();
  const base = env.UPSTREAM_BASE || "https://siambhau69.eu.cc";
  const query = new URLSearchParams({ ...params, key: env.UPSTREAM_KEY || "" });
  const response = await fetch(`${base}${path}?${query}`, {
    headers: {
      "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
      Accept: "*/*",
      "Accept-Language": "es-ES,es;q=0.9,en;q=0.8",
      Referer: "https://siambhau69.eu.cc/",
    },
    // No `cf.cacheEverything`: a cached 429 would poison the stats call.
    cache: "no-store",
  });
  if (!response.ok) throw new Error(`upstream ${response.status} ${response.headers.get("retry-after") || ""}`.trim());
  return response;
}

function numeric(value) {
  if (value === null || value === undefined || value === "") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

async function upstreamRetry(env, path, params, attempts = 3) {
  let lastError;
  for (let attempt = 0; attempt < attempts; attempt += 1) {
    try {
      return await upstream(env, path, params);
    } catch (error) {
      lastError = error;
      if (attempt + 1 < attempts) {
        await new Promise((resolve) => setTimeout(resolve, 700 * 2 ** attempt));
      }
    }
  }
  throw lastError;
}

async function fetchProfile(env, uid, region) {
  const cacheKey = `pi:${uid}:${region}`;
  const cached = await env.FEED.get(cacheKey, "json");
  try {
    const response = await upstreamRetry(env, "/freefireinfo/bhau", { uid, region }, 4);
    const profile = await response.json();
    await env.FEED.put(cacheKey, JSON.stringify(profile), { expirationTtl: 7 * 86400 });
    return profile;
  } catch (error) {
    // The profile endpoint throttles harder than stats. A week-old nickname
    // beats an empty screen, and the stats below still refresh.
    if (cached) return cached;
    throw error;
  }
}

async function fetchPlayer(env, uid, region) {
  let profile = null;
  try {
    profile = await fetchProfile(env, uid, region);
  } catch {
    profile = null;
  }
  const basic = (profile && profile.basicInfo) || {};
  const clan = (profile && profile.clanBasicInfo) || {};
  const pet = (profile && profile.petInfo) || {};
  const social = (profile && profile.socialInfo) || {};

  const career = { matches: 0, wins: 0, kills: 0, deaths: 0, headshots: 0, damage: 0 };
  // Both upstream calls share one tight per-IP throttle. Backoff is the only
  // way to get real career numbers from a Worker egress address.
  try {
    const statsResponse = await upstreamRetry(env, "/freefireinfo/stats", {
      uid,
      region,
      gamemode: "br",
      matchmode: "CAREER",
    }, 4);
    const stats = (await statsResponse.json()).stats || {};
    for (const mode of ["solostats", "duostats", "quadstats"]) {
      const block = stats[mode] || {};
      career.matches += numeric(block.gamesplayed) || 0;
      career.wins += numeric(block.wins) || 0;
      career.kills += numeric(block.kills) || 0;
      const detailed = block.detailedstats || {};
      career.deaths += numeric(detailed.deaths) || 0;
      career.headshots += numeric(detailed.headshots) || 0;
      career.damage += numeric(detailed.damage) || 0;
    }
  } catch {
    // profile only; career stays zeroed
  }

  const shaped = profile
    ? {
        basic: {
          nickname: basic.nickname ?? null,
          accountId: basic.accountId ?? null,
          region: basic.region ?? region,
          level: numeric(basic.level),
          exp: numeric(basic.exp),
          liked: numeric(basic.liked),
          rank: numeric(basic.rank),
          rankingPoints: numeric(basic.rankingPoints),
          csRank: numeric(basic.csRank),
          csRankingPoints: numeric(basic.csRankingPoints),
          title: numeric(basic.title),
          badgeId: numeric(basic.badgeId),
        },
        clan: {
          clanName: clan.clanName ?? null,
          clanLevel: numeric(clan.clanLevel),
          memberNum: numeric(clan.memberNum),
          captainId: clan.captainId ?? null,
        },
        pet: { name: pet.name ?? null, level: numeric(pet.level), exp: numeric(pet.exp) },
        social: { signature: social.signature ?? null, language: social.language ?? null },
        credit: {
          gold: numeric((profile.creditScoreInfo || {}).gold),
          diamond: numeric((profile.diamondCostRes || {}).diamondCost),
        },
      }
    : null;

  if (!shaped && career.matches === 0 && career.kills === 0) {
    throw new Error("upstream sin datos");
  }

  return {
    profile: shaped,
    career,
    rank_points: numeric(basic.rankingPoints) ?? 0,
    cs_points: numeric(basic.csRankingPoints) ?? 0,
  };
}

async function handlePatch(request, env, id) {
  const auth = await authoriseRead(request, env);
  if (!auth.ok) return envelope(401, null, { message: "Sesión no autorizada." });

  const file = PATCH_FILES[id];
  if (!file) return envelope(404, null, { message: "Parche inexistente." });

  const bytes = await env.FEED.get(`p:${id}`, "arrayBuffer");
  if (!bytes) {
    return envelope(503, null, { message: "Parche no publicado todavía." });
  }

  return new Response(bytes, {
    headers: {
      "Content-Type": "application/octet-stream",
      "Content-Disposition": `attachment; filename="${file}"`,
      "Cache-Control": "private, max-age=3600",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

async function handleBanner(request, env) {
  const auth = await authoriseRead(request, env);
  if (!auth.ok) return envelope(401, null, { message: "Sesión no autorizada." });

  const url = new URL(request.url);
  const uid = (url.searchParams.get("uid") || "").trim();
  const region = (url.searchParams.get("region") || "BD").trim().toUpperCase();
  if (!/^\d+$/.test(uid)) return envelope(400, null, { message: "UID inválido." });

  const cacheKey = `bn:${uid}:${region}`;
  const cached = await env.FEED.getWithMetadata(cacheKey, "arrayBuffer");

  // The upstream throttles this Worker's egress per IP, and the banner is the
  // first thing the panel paints. One fetch per UID every six hours, and a
  // stale image beats a 429 on screen.
  try {
    const response = await upstreamRetry(env, "/banner/profile", { uid, region }, 3);
    const bytes = await response.arrayBuffer();
    if (!bytes || bytes.byteLength === 0) throw new Error("empty banner");
    const contentType = response.headers.get("content-type") || "image/png";
    await env.FEED.put(cacheKey, bytes, {
      expirationTtl: 6 * 3600,
      metadata: { contentType },
    });
    return new Response(bytes, {
      headers: {
        "Content-Type": contentType,
        "Cache-Control": "private, max-age=1800",
        "X-Content-Type-Options": "nosniff",
      },
    });
  } catch (error) {
    if (cached.value && cached.value.byteLength > 0) {
      return new Response(cached.value, {
        headers: {
          "Content-Type": (cached.metadata && cached.metadata.contentType) || "image/png",
          "Cache-Control": "private, max-age=300",
          "X-Content-Type-Options": "nosniff",
        },
      });
    }
    return envelope(502, null, { message: "Banner no disponible." });
  }
}

async function handleFeedGet(request, env) {
  const stored = await env.FEED.get("live", "json");
  const feed = stored || {
    revision: 1,
    updated: Math.floor(Date.now() / 1000),
    notice: null,
    minBuild: "2.0.0",
    killSwitch: false,
    news: [],
    store: [],
    tutorials: [],
    socials: [],
  };

  // Signed with the license key: the app verifies with the pinned public key,
  // so a captured response cannot be replayed after an edit.
  const body = utf8(canonicalJSON(feed));
  const signature = new Uint8Array(
    await crypto.subtle.sign({ name: "Ed25519" }, await signingKey(env), body),
  );

  return new Response(body, {
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-cache",
      "X-Nexium-Feed-Sig": b64u(signature),
      "X-Nexium-Revision": String(feed.revision || 0),
      "X-Content-Type-Options": "nosniff",
    },
  });
}

async function handleFeedPut(request, env) {
  const token = request.headers.get("X-Nexium-Admin") || "";
  const expected = env.FEED_ADMIN_TOKEN || "";
  if (!expected || !timingSafeEqual(utf8(token), utf8(expected))) {
    return envelope(401, null, { message: "Admin token inválido." });
  }

  let feed;
  try {
    feed = await request.json();
  } catch {
    return envelope(400, null, { message: "JSON inválido." });
  }
  if (!feed || typeof feed !== "object" || Array.isArray(feed)) {
    return envelope(400, null, { message: "Se esperaba un objeto." });
  }

  const current = (await env.FEED.get("live", "json")) || { revision: 0 };
  // Revision is server-owned: a client cannot pin it and freeze updates.
  feed.revision = Number(current.revision || 0) + 1;
  feed.updated = Math.floor(Date.now() / 1000);

  await env.FEED.put("live", JSON.stringify(feed));
  return envelope(200, { revision: feed.revision, updated: feed.updated });
}

async function handleAttest(request, env) {
  const device = request.headers.get("X-Nexium-Device") || "";
  if (!/^[A-Za-z0-9_-]{16,64}$/.test(device)) {
    return envelope(400, null, { message: "Dispositivo inválido." });
  }

  // One report per device per hour: the endpoint is unauthenticated by
  // necessity (it runs before activation) and must not become free storage.
  const gate = `ag:${device}`;
  if (await env.FEED.get(gate)) {
    return envelope(200, { received: true, deduplicated: true });
  }

  const raw = await request.text();
  if (raw.length > 4096) {
    return envelope(413, null, { message: "Reporte demasiado grande." });
  }

  await env.FEED.put(gate, "1", { expirationTtl: 3600 });
  await env.FEED.put(
    `a:${Date.now()}:${b64u(crypto.getRandomValues(new Uint8Array(4)))}`,
    raw,
    { expirationTtl: 7 * 86400 },
  );
  return envelope(200, { received: true });
}

// ---------------------------------------------------------------------------
// key minting

function mintKeyString() {
  const bytes = crypto.getRandomValues(new Uint8Array(12));
  let body = "";
  for (let i = 0; i < 12; i++) {
    if (i === 4 || i === 8) body += "-";
    body += KEY_ALPHABET[bytes[i] % KEY_ALPHABET.length];
  }
  return `NEXM-${body}`;
}

async function mintLicense(env, { days = 30, plan = "EXTERNAL", source = "admin", owner = "" } = {}) {
  const planName = String(plan || "EXTERNAL").toUpperCase();
  if (!PLANS[planName]) throw new Error("Plan inexistente.");
  const span = Math.min(MINT_MAX_DAYS, Math.max(1, Number.parseInt(days, 10) || 30));
  const now = Math.floor(Date.now() / 1000);

  let key = "";
  for (let attempt = 0; attempt < 5; attempt++) {
    const candidate = mintKeyString();
    if (!(await env.LICENSES.get(`k:${candidate}`))) {
      key = candidate;
      break;
    }
  }
  if (!key) throw new Error("No se pudo reservar una key.");

  const entry = {
    plan: planName,
    device: null,
    udid: null,
    issued: now,
    expires: now + span * 86400,
    revoked: false,
    source,
    owner: String(owner || "").slice(0, 64),
  };
  await env.LICENSES.put(`k:${key}`, JSON.stringify(entry));
  return { key, plan: planName, days: span, expires: entry.expires };
}

async function handleAdminMint(request, env) {
  const token = request.headers.get("X-Nexium-Admin") || "";
  const expected = env.FEED_ADMIN_TOKEN || "";
  if (!expected || !timingSafeEqual(utf8(token), utf8(expected))) {
    return envelope(401, null, { message: "Admin token inválido." });
  }

  let body = {};
  try {
    body = (await request.json()) || {};
  } catch {
    body = {};
  }

  const count = Math.min(50, Math.max(1, Number.parseInt(body.count, 10) || 1));
  const keys = [];
  try {
    for (let i = 0; i < count; i++) {
      keys.push(await mintLicense(env, { days: body.days, plan: body.plan, source: "admin" }));
    }
  } catch (error) {
    return envelope(400, null, { message: error.message || "No se pudo generar la key." });
  }
  return envelope(200, { keys });
}

async function handleAdminRevoke(request, env) {
  const token = request.headers.get("X-Nexium-Admin") || "";
  const expected = env.FEED_ADMIN_TOKEN || "";
  if (!expected || !timingSafeEqual(utf8(token), utf8(expected))) {
    return envelope(401, null, { message: "Admin token inválido." });
  }
  let body = {};
  try {
    body = (await request.json()) || {};
  } catch {
    body = {};
  }
  const key = String(body.key || "").toUpperCase().trim();
  const entry = key ? await readLicense(env, key) : null;
  if (!entry) return envelope(404, null, { message: "Key inexistente." });
  entry.revoked = true;
  await writeLicense(env, key, entry, entry.device);
  return envelope(200, { key, revoked: true });
}

/// Enrols keys that were minted elsewhere (resellers, the global control
/// panel, a printed batch) without waiting for that system to expose them
/// here. The key becomes a normal local licence: it binds to the first device
/// that activates it and follows the same revoke/release rules.
async function handleAdminImport(request, env) {
  const token = request.headers.get("X-Nexium-Admin") || "";
  const expected = env.FEED_ADMIN_TOKEN || "";
  if (!expected || !timingSafeEqual(utf8(token), utf8(expected))) {
    return envelope(401, null, { message: "Admin token inválido." });
  }

  let body = {};
  try {
    body = (await request.json()) || {};
  } catch {
    body = {};
  }

  const raw = (Array.isArray(body.keys) ? body.keys : body.key ? [body.key] : [])
    .map((value) => (typeof value === "string" ? { key: value } : value))
    .filter((value) => value && typeof value === "object");
  if (raw.length === 0) return envelope(400, null, { message: "Sin keys." });
  if (raw.length > 200) return envelope(400, null, { message: "Demasiadas keys por lote." });

  const planName = String(body.plan || "EXTERNAL").toUpperCase();
  if (!PLANS[planName]) return envelope(400, null, { message: "Plan inexistente." });
  const span = Math.min(MINT_MAX_DAYS, Math.max(1, Number.parseInt(body.days, 10) || 30));
  const now = Math.floor(Date.now() / 1000);

  const imported = [];
  const skipped = [];
  for (const value of raw) {
    const key = String(value.key || "").toUpperCase().trim();
    if (!KEY_SHAPE.test(key)) {
      skipped.push({ key, reason: "formato" });
      continue;
    }
    // A generator that knows the real expiry keeps it; otherwise the batch
    // default applies. Expiries in the past are clamped forward so an import
    // never creates a dead key by accident.
    const claimed = Math.floor(Number(value.expires) || 0);
    const expires = claimed > now ? claimed : now + span * 86400;
    const existing = await env.LICENSES.get(`k:${key}`, "json");
    if (existing) {
      skipped.push({ key, reason: "existe" });
      continue;
    }
    const entry = {
      plan: planName,
      device: null,
      udid: null,
      issued: now,
      expires,
      revoked: false,
      source: "import",
      owner: String(body.owner || "").slice(0, 64),
    };
    await env.LICENSES.put(`k:${key}`, JSON.stringify(entry));
    imported.push({ key, expires });
  }
  return envelope(200, { imported, skipped, days: span, plan: planName });
}

// ---------------------------------------------------------------------------
// Telegram bot

const TG_HELP = [
  "NEXIUM · generador de keys",
  "",
  "/key [días] [plan] [cantidad]  — crea keys (por defecto 30 días, EXTERNAL, 1)",
  "/info NEXM-XXXX-XXXX-XXXX     — estado de una key",
  "/revoke NEXM-XXXX-XXXX-XXXX   — revoca",
  "/unbind NEXM-XXXX-XXXX-XXXX   — libera dispositivo y UDID",
  "/stats                        — cuántas keys hay",
  "/id                           — tu id de Telegram",
].join("\n");

async function telegramSend(env, chatID, text) {
  if (!env.TELEGRAM_BOT_TOKEN) return;
  await fetch(`https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: chatID, text, disable_web_page_preview: true }),
  });
}

function telegramAdmins(env) {
  return String(env.TELEGRAM_ADMIN_IDS || "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);
}

function formatKeyReply(minted) {
  const expires = new Date(minted.expires * 1000).toISOString().slice(0, 10);
  return [
    "KEY NEXIUM",
    minted.key,
    `Plan: ${minted.plan}`,
    `Días: ${minted.days}`,
    `Vence: ${expires}`,
    "",
    "Se liga al primer dispositivo + UDID que la active.",
  ].join("\n");
}

async function handleTelegram(request, env) {
  const secret = env.TELEGRAM_WEBHOOK_SECRET || "";
  const presented = request.headers.get("X-Telegram-Bot-Api-Secret-Token") || "";
  if (!secret || !timingSafeEqual(utf8(presented), utf8(secret))) {
    return envelope(401, null, { message: "Webhook no autorizado." });
  }
  if (!env.TELEGRAM_BOT_TOKEN) {
    return envelope(503, null, { message: "Falta TELEGRAM_BOT_TOKEN." });
  }

  let update;
  try {
    update = await request.json();
  } catch {
    return envelope(200, { ok: true });
  }

  const message = update?.message || update?.edited_message;
  const text = String(message?.text || "").trim();
  const chatID = message?.chat?.id;
  if (!chatID || !text) return envelope(200, { ok: true });

  const from = String(message?.from?.id || "");
  if (!telegramAdmins(env).includes(from)) {
    await telegramSend(env, chatID, "No autorizado.");
    return envelope(200, { ok: true });
  }

  const parts = text.split(/\s+/);
  const command = parts[0].toLowerCase().split("@")[0];
  const args = parts.slice(1);

  if (command === "/start" || command === "/help") {
    await telegramSend(env, chatID, TG_HELP);
    return envelope(200, { ok: true });
  }

  if (command === "/id") {
    await telegramSend(env, chatID, `chat: ${chatID}\nfrom: ${from}`);
    return envelope(200, { ok: true });
  }

  if (command === "/key" || command === "/genkey") {
    const days = Number.parseInt(args[0], 10) || 30;
    const plan = (args[1] || "EXTERNAL").toUpperCase();
    const count = Math.min(5, Math.max(1, Number.parseInt(args[2], 10) || 1));
    try {
      for (let i = 0; i < count; i++) {
        const minted = await mintLicense(env, {
          days,
          plan,
          source: "telegram",
          owner: from,
        });
        await telegramSend(env, chatID, formatKeyReply(minted));
      }
    } catch (error) {
      await telegramSend(env, chatID, error.message || "No se pudo generar la key.");
    }
    return envelope(200, { ok: true });
  }

  if (command === "/info" || command === "/revoke" || command === "/unbind") {
    const key = String(args[0] || "").toUpperCase();
    if (!/^NEXM-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(key)) {
      await telegramSend(env, chatID, "Formato: /" + command.slice(1) + " NEXM-XXXX-XXXX-XXXX");
      return envelope(200, { ok: true });
    }
    const entry = await readLicense(env, key);
    if (!entry) {
      await telegramSend(env, chatID, "Key inexistente.");
      return envelope(200, { ok: true });
    }

    if (command === "/revoke") {
      entry.revoked = true;
      await writeLicense(env, key, entry, entry.device);
      await telegramSend(env, chatID, `${key} revocada.`);
      return envelope(200, { ok: true });
    }

    if (command === "/unbind") {
      const previous = entry.device;
      entry.device = null;
      entry.udid = null;
      await writeLicense(env, key, entry, previous);
      await telegramSend(env, chatID, `${key} liberada: sin dispositivo ni UDID.`);
      return envelope(200, { ok: true });
    }

    const expires = new Date(Number(entry.expires) * 1000).toISOString().slice(0, 10);
    await telegramSend(env, chatID, [
      key,
      `Plan: ${entry.plan}`,
      `Estado: ${entry.revoked ? "revocada" : entry.device ? "activa" : "sin activar"}`,
      `Dispositivo: ${entry.device || "-"}`,
      `UDID: ${entry.udid || "-"}`,
      `Vence: ${expires}`,
    ].join("\n"));
    return envelope(200, { ok: true });
  }

  if (command === "/stats") {
    let cursor;
    let total = 0;
    do {
      const page = await env.LICENSES.list({ prefix: "k:", cursor, limit: 1000 });
      total += page.keys.length;
      cursor = page.list_complete ? undefined : page.cursor;
    } while (cursor && total < 10000);
    await telegramSend(env, chatID, `Keys registradas: ${total}${total >= 10000 ? "+" : ""}`);
    return envelope(200, { ok: true });
  }

  await telegramSend(env, chatID, TG_HELP);
  return envelope(200, { ok: true });
}

async function handleCurtain(request, path) {
  if (path === "/api/v1/status") {
    return jsonResponse(200, JSON.stringify({
      ok: true,
      service: "nexium",
      version: "1.4.2",
      region: "eu-west",
      builds: ["2.0.0"],
    }));
  }
  if (path === "/api/v1/license" && request.method === "POST") {
    const now = Math.floor(Date.now() / 1000);
    let device = "unknown";
    try {
      device = String((await request.json()).device || "unknown");
    } catch {
      // keep default
    }
    return jsonResponse(200, JSON.stringify({
      ok: true,
      data: {
        state: "active",
        token: await decoyToken(),
        key: DEMO_KEY,
        plan: "EXTERNAL",
        expires: now + 86400,
        features: PLANS.EXTERNAL,
        server_time: now,
      },
      nonce: b64u(crypto.getRandomValues(new Uint8Array(12))),
      signed_at: now,
    }));
  }
  if (path === "/api/v1/player") {
    return jsonResponse(200, JSON.stringify({
      ok: true,
      data: {
        profile: {
          basic: {
            nickname: "NEXIUM",
            accountId: "1000000000",
            region: "BD",
            level: 70,
            rankingPoints: 7020,
            csRankingPoints: 104,
          },
        },
        career: { matches: 5841, wins: 496, kills: 11865, deaths: 5345, headshots: 2140, damage: 5646090 },
        rank_points: 7020,
        cs_points: 104,
      },
      nonce: b64u(crypto.getRandomValues(new Uint8Array(12))),
      signed_at: Math.floor(Date.now() / 1000),
    }));
  }
  return jsonResponse(404, '{"ok":false,"message":"Ruta no encontrada."}');
}

// ---------------------------------------------------------------------------
// router

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;

    if (path === "/healthz") {
      return envelope(200, { status: "ok", edge: request.cf?.colo || "local" });
    }

    if (path.startsWith("/api/v1/")) {
      return handleCurtain(request, path);
    }

    if (path === "/api/v2/license" && request.method === "POST") {
      return handleLicense(request, env);
    }
    if (path === "/api/v2/player" && request.method === "GET") {
      return handlePlayer(request, env);
    }
    if (path === "/api/v2/banner" && request.method === "GET") {
      return handleBanner(request, env);
    }
    const patchMatch = path.match(/^\/api\/v2\/patch\/([a-z0-9-]+)$/);
    if (patchMatch && request.method === "GET") {
      return handlePatch(request, env, patchMatch[1]);
    }
    if (path === "/api/v2/feed") {
      if (request.method === "GET") return handleFeedGet(request, env);
      if (request.method === "POST" || request.method === "PUT") return handleFeedPut(request, env);
    }
    if (path === "/api/v2/attest" && request.method === "POST") {
      return handleAttest(request, env);
    }
    if (path === "/api/v2/admin/key" && request.method === "POST") {
      return handleAdminMint(request, env);
    }
    if (path === "/api/v2/admin/revoke" && request.method === "POST") {
      return handleAdminRevoke(request, env);
    }
    if (path === "/api/v2/admin/import" && request.method === "POST") {
      return handleAdminImport(request, env);
    }
    if (path === "/api/v2/telegram" && request.method === "POST") {
      return handleTelegram(request, env);
    }

    return envelope(404, null, { message: "Ruta no encontrada." });
  },
};
