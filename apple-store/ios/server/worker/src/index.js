/**
 * NEXIUM edge API — Cloudflare Worker.
 *
 * Replaces the Python license server for production:
 *   - Ed25519 license tokens bound to a device fingerprint
 *   - HMAC-signed request/response envelopes (same derivation as the app)
 *   - KV-backed legacy license registry plus global D1 Nexium keys
 *   - two decoy /api/v1 routes that look primary and are useless
 *
 * Deploy:
 *   wrangler kv namespace create LICENSES
 *   wrangler kv namespace create DEVICES
 *   wrangler kv namespace create FEED
 *   wrangler secret put LICENSE_PRIVATE_KEY   # PKCS8 DER, base64
 *   wrangler secret put FEED_ADMIN_TOKEN
 *   wrangler secret put UPSTREAM_KEY          # optional player proxy
 *   wrangler secret put NEXIUM_GLOBAL_KEY_SECRET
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
const NONCE_WINDOW = 600;
const CLOCK_SKEW = 300;
const MAX_FAILURES = 12;
const FAILURE_WINDOW = 900;

const PLANS = {
  EXTERNAL: ["panel", "store", "stats", "social", "tutorials", "patches"],
};

// TryStore aim packages, imported into NEXIUM. The id is stable; the file is
// what the client writes to disk after verifying the feed hash.
const PATCH_FILES = {
  "head": "head.TRYSTORE",
  "neck": "neck.TRYSTORE",
  "drag": "drag.TRYSTORE",
  "pecho": "pecho.TRYSTORE",
  "cuello-drag": "cuello-drag.TRYSTORE",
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

async function keyForDevice(env, device) {
  return env.DEVICES.get(`d:${device}`);
}

async function globalKeyHash(env, key) {
  const secret = String(env.NEXIUM_GLOBAL_KEY_SECRET || "");
  if (!secret || !env.DB) return null;
  return hex(await hmac(utf8(secret), utf8(key.trim().toUpperCase())));
}

async function readGlobalNexiumLicense(env, key) {
  if (!env.DB || !/^NEXM-[A-Z0-9]{6}-[A-Z0-9]{6}-[A-Z0-9]{6}$/i.test(key)) return null;
  const keyHash = await globalKeyHash(env, key);
  if (!keyHash) return null;
  let row;
  try {
    row = await env.DB.prepare(
      "SELECT g.id,g.status,g.expires_at,g.created_at,p.slug FROM global_keys g JOIN projects p ON p.id=g.project_id WHERE g.key_hash=?1 AND p.slug='nexium' LIMIT 1",
    ).bind(keyHash).first();
  } catch (error) {
    console.error("nexium_global_lookup_failed", error?.message || String(error));
    return null;
  }
  if (!row) return null;
  const local = await env.LICENSES.get(`k:${key}`, "json");
  const now = Math.floor(Date.now() / 1000);
  return {
    plan: "EXTERNAL",
    device: local?.device || null,
    issued: local?.issued || Number(row.created_at) || now,
    expires: Number(row.expires_at),
    revoked: row.status !== "active" || Number(row.expires_at) <= now,
    globalId: Number(row.id),
  };
}

// ---------------------------------------------------------------------------
// tokens

async function issueToken(env, key, entry, device) {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    key: key.toUpperCase(),
    device,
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

  if (!key || !device) return envelope(400, null, { message: "Key y dispositivo son obligatorios." });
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
  const entry = (await readGlobalNexiumLicense(env, key)) || await readLicense(env, key);
  if (!entry) return envelope(404, null, { message: "Key inexistente.", signKey: mac });
  if (entry.revoked) return envelope(403, null, { message: "Key revocada.", signKey: mac });

  const now = Math.floor(Date.now() / 1000);

  if (action === "activate") {
    // The demo key is a test credential: rebinding is allowed so a reinstall or
    // a cleared keychain does not lock the sample build out.
    if (entry.device && entry.device !== device && key !== DEMO_KEY) {
      return envelope(409, null, { message: "Key activa en otro dispositivo.", signKey: mac });
    }
    const previousDevice = entry.device;
    entry.device = device;
    entry.issued = entry.issued || now;
    if (entry.expires <= now) entry.expires = now + DEMO_DAYS * 86400;
    await writeLicense(env, key, entry, previousDevice);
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

  if (entry.device !== device) {
    return envelope(409, null, { message: "Key activa en otro dispositivo.", signKey: mac });
  }

  if (action === "release") {
    const previousDevice = entry.device;
    entry.device = null;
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
      expirationTtl: 120,
    });
    return envelope(200, payload, { signKey: mac });
  } catch (error) {
    return envelope(502, null, { message: `Datos no disponibles: ${error.message}`, signKey: mac });
  }
}

async function upstream(env, path, params) {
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

async function fetchPlayer(env, uid, region) {
  const profileResponse = await upstreamRetry(env, "/freefireinfo/bhau", { uid, region }, 3);
  const profile = await profileResponse.json();
  const basic = profile.basicInfo || {};
  const clan = profile.clanBasicInfo || {};
  const pet = profile.petInfo || {};
  const social = profile.socialInfo || {};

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

  return {
    profile: {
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
    },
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

  // Proxy the bytes instead of redirecting: a Location header would hand the
  // upstream key to every client that follows it.
  const base = env.UPSTREAM_BASE || "https://siambhau69.eu.cc";
  const target = `${base}/banner/profile?` + new URLSearchParams({
    uid,
    region,
    key: env.UPSTREAM_KEY || "",
  });

  try {
    const upstreamResponse = await fetch(target, {
      headers: {
        "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
        Accept: "image/*,*/*",
      },
      cf: { cacheTtl: 300, cacheEverything: true },
    });
    if (!upstreamResponse.ok) {
      return envelope(upstreamResponse.status, null, { message: "Banner no disponible." });
    }
    return new Response(await upstreamResponse.arrayBuffer(), {
      headers: {
        "Content-Type": upstreamResponse.headers.get("content-type") || "image/png",
        "Cache-Control": "private, max-age=300",
        "X-Content-Type-Options": "nosniff",
      },
    });
  } catch (error) {
    return envelope(502, null, { message: `Banner no disponible: ${error.message}` });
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
    try {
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

      return envelope(404, null, { message: "Ruta no encontrada." });
    } catch (error) {
      console.error("nexium_request_failed", error?.message || String(error));
      return envelope(503, null, { message: "Servicio de licencias temporalmente no disponible." });
    }
  },
};
