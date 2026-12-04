/**
 * KERNAL API — the backend the client58 IPA talks to.
 *
 * Replaces the three vendor workers that this build was pinned to:
 *
 *   kernal-app-updates  policy, ticket, assets, security, avatar session,
 *                       heartbeat, characters, model, art
 *   kernal-diagnostics  /v1/batches
 *   (player data stays on developers.freefirecommunity.com; that key is live)
 *
 * Contracts are the ones the client enforces:
 *   - policy/ticket envelopes: b64url payload + b64url DER P-256 signature,
 *     `signature_algorithm` literal, `kid` matching the plist.
 *   - character poll: state/profile.uid/model.url/model.sha256/model.pieces.
 *   - session cookie: __Host-avatar_session, Secure, Path=/, no Domain.
 *
 * Bindings: ASSETS (KV) holds model.glb, art.png and short-lived request ids.
 */

const ORIGIN = "https://kernal-api.burgoajustin.workers.dev";
const CLIENT = 5501743;
const REVISION = 89;
const BUNDLE_ID = "com.apple.mobile.MobileHouseArrest";
const CREDENTIAL = "bgEYLMYFFjmeXLgLj0ecAVDbIXVn4_3rCZwG47HiDy4";
const KID = "905caa64fd69481e0bcc62736ab8bd102ea935c7580f2d9a6c595ffed97a835b";
const MODEL_SHA256 = "d9d79d17843e7054f682a5c192a4a7b5b2400661df236b6bdcba957c5c1bab38";
// Digest the client checks in every signed envelope. It is a release tag, not
// a file the app downloads from this route.
const RELEASE_SHA256 = "1502e9060c53447a8106b67b73f117a62be4a562b9cba1a24a66aa480d7235ac";
// Two content paths the menu's AssetManager replaces and restores. They must
// match the bundle layout the client validates (prefix + name charset).
const WEAPON_PATH = "Documents/contentcache/Optional/ios/gameassetbundles/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D";
const NECK_PATH = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D";
const PRIVATE_JWK = {"kty":"EC","crv":"P-256","x":"UNV__UhHOBPthRfh_3hMxVoRGsKN0egz4SxPKCR5E6g","y":"zHqw1qW_HBTi7YkGtKRHjMr1duvszJ1C7azSw6Tobws","d":"KRu0UTXzo1iyuzgQ8mBXDhOD6hQ5SaIRd-ZBwUKuCps","key_ops":["sign"],"ext":true};

const JSON_HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
};
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

function json(status, body, extra = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...JSON_HEADERS, ...CORS, ...extra },
  });
}

function b64url(bytes) {
  let text = "";
  for (const byte of bytes) text += String.fromCharCode(byte);
  return btoa(text).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function randomToken(bytes) {
  const buffer = new Uint8Array(bytes);
  crypto.getRandomValues(buffer);
  return b64url(buffer);
}

function derLength(length) {
  if (length < 0x80) return [length];
  const out = [];
  let value = length;
  while (value > 0) {
    out.unshift(value & 0xff);
    value >>= 8;
  }
  return [0x80 | out.length, ...out];
}

function derInteger(bytes) {
  let start = 0;
  while (start < bytes.length - 1 && bytes[start] === 0) start += 1;
  let body = Array.from(bytes.slice(start));
  if (body[0] & 0x80) body = [0, ...body];
  return [0x02, ...derLength(body.length), ...body];
}

function rawToDer(raw) {
  const r = derInteger(raw.slice(0, 32));
  const s = derInteger(raw.slice(32));
  const body = [...r, ...s];
  return Uint8Array.from([0x30, ...derLength(body.length), ...body]);
}

let signingKey = null;

async function signEnvelope(payload) {
  if (!signingKey) {
    signingKey = await crypto.subtle.importKey(
      "jwk",
      PRIVATE_JWK,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"],
    );
  }
  const bytes = new TextEncoder().encode(JSON.stringify(payload));
  const raw = new Uint8Array(
    await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, signingKey, bytes),
  );
  return {
    payload: b64url(bytes),
    signature: b64url(rawToDer(raw)),
    signature_algorithm: "ECDSA_P256_SHA256_DER",
    kid: KID,
  };
}

function authorized(request) {
  const header = request.headers.get("Authorization") || "";
  return header === `Bearer ${CREDENTIAL}`;
}

function cookieValue(request, name) {
  const header = request.headers.get("Cookie") || "";
  for (const part of header.split(";")) {
    const index = part.indexOf("=");
    if (index < 0) continue;
    if (part.slice(0, index).trim() === name) return part.slice(index + 1).trim();
  }
  return null;
}

const STUDIO = `<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>KERNAL Studio</title>
<style>
html,body{margin:0;height:100%;background:transparent;color:#fff;font:14px -apple-system,system-ui,sans-serif}
#form{position:absolute;left:-9999px;top:-9999px}
#stage{position:absolute;inset:0;display:flex;align-items:center;justify-content:center}
#stage canvas{width:100%!important;height:100%!important;display:block}
</style></head>
<body>
<form id="form" onsubmit="return false">
  <input id="uid" autocomplete="off"><select id="region"><option>US</option></select>
</form>
<div id="stage"></div>
<script>
window.kernalNativeSceneKit = true;
window.kernalStudioReady = true;
window.dispatchEvent(new Event('kernal-studio-ready'));
(() => {
  const form = document.getElementById('form');
  if (!form) return;
  form.addEventListener('submit', (event) => event.preventDefault());
})();
</script>
</body></html>`;

async function serveAsset(env, key, type) {
  const body = await env.ASSETS.get(key, "arrayBuffer");
  if (!body) return json(404, { ok: false, code: "NOT_FOUND" });
  return new Response(body, {
    status: 200,
    headers: {
      "Content-Type": type,
      "Content-Length": String(body.byteLength),
      "Cache-Control": "public, max-age=300",
      ...CORS,
    },
  });
}

async function handle(request, env, url) {
  const path = url.pathname;
  const method = request.method;

  if (method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });

  if (path === "/api/health") {
    return json(200, { ok: true, origin: ORIGIN, client: CLIENT, revision: REVISION });
  }

  if (path === "/" && method === "GET") {
    return new Response(STUDIO, {
      status: 200,
      headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" },
    });
  }

  if (path === "/v1/policy" && method === "POST") {
    if (!authorized(request)) return json(401, { ok: false, code: "UNAUTHORIZED" });
    let body = {};
    try {
      body = await request.json();
    } catch {
      return json(400, { ok: false, code: "INVALID_INPUT" });
    }
    const nonce = typeof body.nonce === "string" ? body.nonce : "";
    const now = Math.floor(Date.now() / 1000);
    const payload = {
      // KUDecodeEnvelope expects the envelope schema (1), not the plist
      // config schema (3).
      schema: 1,
      kind: "policy",
      client: CLIENT,
      bundle_id: BUNDLE_ID,
      current_revision: REVISION,
      request_nonce: nonce,
      policy_seq: Date.now(),
      release_id: "kernal-r89-live",
      min_revision: REVISION,
      latest_revision: REVISION,
      issued_at: now,
      mandatory: false,
      sha256: RELEASE_SHA256,
      // KWFAcceptTrustedPolicy: schema 1, generation 1..1e9, lease exactly
      // 300 s. The app refreshes the policy every 60 s, so the lease holds.
      feature_controls: {
        schema: 1,
        generation: 1000000000,
        weapons_enabled: true,
        lease_seconds: 300,
      },
      // KGRConfig: exactly four keys, version 1, both routes validated by
      // KGRPath. KGRInstall is already armed; this pins the two destinations.
      global_routes: {
        version: 1,
        updated_at: now,
        weapon_path: WEAPON_PATH,
        neck_path: NECK_PATH,
      },
      remote_assets: [],
    };
    return json(200, await signEnvelope(payload));
  }

  if (path === "/v1/ticket" && method === "POST") {
    if (!authorized(request)) return json(401, { ok: false, code: "UNAUTHORIZED" });
    let body = {};
    try {
      body = await request.json();
    } catch {
      return json(400, { ok: false, code: "INVALID_INPUT" });
    }
    const nonce = typeof body.nonce === "string" ? body.nonce : "";
    const now = Math.floor(Date.now() / 1000);
    const payload = {
      schema: 1,
      kind: "ticket",
      client: CLIENT,
      bundle_id: BUNDLE_ID,
      current_revision: REVISION,
      request_nonce: nonce,
      policy_seq: Date.now(),
      release_id: typeof body.expected_release === "string" ? body.expected_release : "kernal-r89-live",
      min_revision: REVISION,
      latest_revision: REVISION,
      issued_at: now,
      sha256: RELEASE_SHA256,
      // KUManifestURL refuses anything more than 120 s ahead.
      manifest_url: `${ORIGIN}/m/${randomToken(32)}`,
      expires_at: now + 90,
    };
    return json(200, await signEnvelope(payload));
  }

  if (path === "/v1/assets/download" && method === "POST") {
    if (!authorized(request)) return json(401, { ok: false, code: "UNAUTHORIZED" });
    let body = {};
    try {
      body = await request.json();
    } catch {
      return json(400, { ok: false, code: "INVALID_INPUT" });
    }
    const digest = typeof body.sha256 === "string" ? body.sha256.toLowerCase() : "";
    if (!/^[0-9a-f]{64}$/.test(digest)) return json(400, { ok: false, code: "INVALID_INPUT" });
    return serveAsset(env, `asset:${digest}`, "application/octet-stream");
  }

  if (path === "/v1/security/report" && method === "POST") {
    if (!authorized(request)) return json(401, { ok: false, code: "UNAUTHORIZED" });
    return json(200, { ok: true });
  }

  if (path === "/v1/batches" && method === "POST") {
    return json(200, { ok: true });
  }

  if (path === "/v1/kernal/session" && method === "POST") {
    const token = randomToken(32);
    return json(
      200,
      { ok: true },
      {
        "Set-Cookie": `__Host-avatar_session=${token}; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=1800`,
      },
    );
  }

  if (path === "/v1/kernal/heartbeat" && method === "POST") {
    return json(200, { ok: true, refresh_after: 30 });
  }

  if (path === "/v1/characters" && method === "POST") {
    let body = {};
    try {
      body = await request.json();
    } catch {
      return json(400, { ok: false, code: "INVALID_INPUT" });
    }
    const uid = typeof body.uid === "string" && body.uid.length <= 128 ? body.uid : null;
    if (!uid) return json(400, { ok: false, code: "INVALID_INPUT" });
    const requestId = randomToken(24);
    await env.ASSETS.put(`req:${requestId}`, JSON.stringify({ uid, region: body.region || "US" }), {
      expirationTtl: 600,
    });
    return json(202, { requestId });
  }

  const poll = path.match(/^\/v1\/characters\/([A-Za-z0-9_-]{32})$/);
  if (poll && method === "GET") {
    const stored = await env.ASSETS.get(`req:${poll[1]}`);
    if (!stored) return json(404, { ok: false, code: "NOT_FOUND" });
    const record = JSON.parse(stored);
    return json(200, {
      state: "ready",
      statsPending: false,
      profile: {
        uid: record.uid,
        name: "",
        region: record.region || "US",
        items: [],
        stats: {},
      },
      model: {
        url: `/v1/characters/${poll[1]}/model.glb`,
        sha256: MODEL_SHA256,
        pieces: 1,
      },
    });
  }

  const model = path.match(/^\/v1\/characters\/([A-Za-z0-9_-]{32})\/model\.glb$/);
  if (model && method === "GET") {
    return serveAsset(env, "model.glb", "model/gltf-binary");
  }

  const art = path.match(/^\/v1\/art\/([A-Za-z0-9]{1,32})\/([A-Za-z0-9_-]{1,64})$/);
  if (art && method === "GET") {
    return serveAsset(env, "art.png", "image/png");
  }

  const manifest = path.match(/^\/m\/([A-Za-z0-9_-]{43})$/);
  if (manifest && method === "GET") {
    const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>items</key><array><dict>
<key>assets</key><array><dict>
<key>kind</key><string>software-package</string>
<key>url</key><string>${ORIGIN}/v1/assets/download</string>
</dict></array>
<key>metadata</key><dict>
<key>bundle-identifier</key><string>${BUNDLE_ID}</string>
<key>bundle-version</key><string>89.18</string>
<key>kind</key><string>software</string>
<key>title</key><string>KERNAL</string>
</dict>
</dict></array>
</dict></plist>`;
    return new Response(plist, {
      status: 200,
      headers: { "Content-Type": "text/xml; charset=utf-8", "Cache-Control": "no-store" },
    });
  }

  return json(404, { ok: false, code: "NOT_FOUND" });
}

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env, new URL(request.url));
    } catch (error) {
      return json(500, { ok: false, code: "INTERNAL", message: String(error && error.message) });
    }
  },
};
