#!/usr/bin/env node
// End-to-end check for the signed v2 API.
// Usage: node test-v2.mjs

import { webcrypto } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const workerSecrets = JSON.parse(fs.readFileSync(path.join(here, "worker-secrets.json"), "utf8"));
const appSecrets = JSON.parse(
  fs.readFileSync(path.join(here, "..", "xiter-ios", "Tools", "secrets.json"), "utf8")
);

const BASE = appSecrets.apiBase.replace(/\/+$/, "");
const DEVICE = [...webcrypto.getRandomValues(new Uint8Array(16))]
  .map((byte) => byte.toString(16).padStart(2, "0"))
  .join("");
const encoder = new TextEncoder();

const hex = (bytes) => [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
const b64 = (bytes) => Buffer.from(bytes).toString("base64");

async function sha256hex(text) {
  const digest = await webcrypto.subtle.digest("SHA-256", encoder.encode(text));
  return hex(new Uint8Array(digest));
}

function randomHex(count) {
  return hex(webcrypto.getRandomValues(new Uint8Array(count)));
}

const deviceKeys = await webcrypto.subtle.generateKey(
  { name: "ECDSA", namedCurve: "P-256" },
  true,
  ["sign", "verify"]
);
const devicePublic = new Uint8Array(
  await webcrypto.subtle.exportKey("raw", deviceKeys.publicKey)
);
const devicePublicBase64 = b64(devicePublic);

async function signedRequest(method, route, body = null, bearer = "") {
  const nonce = randomHex(16);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const raw = body ? JSON.stringify(body) : "";
  const digest = await sha256hex(raw);
  const canonical = [method, route, nonce, timestamp, digest, DEVICE].join("\n");

  const secretBytes = Uint8Array.from(
    workerSecrets.clientSecret.match(/../g).map((pair) => parseInt(pair, 16))
  );
  const hmacKey = await webcrypto.subtle.importKey(
    "raw",
    secretBytes,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const auth = hex(
    new Uint8Array(await webcrypto.subtle.sign("HMAC", hmacKey, encoder.encode(canonical)))
  );
  const proof = new Uint8Array(
    await webcrypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      deviceKeys.privateKey,
      encoder.encode(`${canonical}\n${devicePublicBase64}`)
    )
  );

  const response = await fetch(`${BASE}${route}`, {
    method,
    headers: {
      "Content-Type": "application/json",
      "X-Xiter-Nonce": nonce,
      "X-Xiter-Ts": timestamp,
      "X-Xiter-Auth": auth,
      "X-Xiter-Device": DEVICE,
      "X-Xiter-Key": devicePublicBase64,
      "X-Xiter-Proof": b64(proof),
      ...(bearer ? { Authorization: `Bearer ${bearer}` } : {})
    },
    body: body ? raw : undefined
  });
  const text = await response.text();

  const signature = response.headers.get("X-Xiter-Sig");
  const publicRaw = Uint8Array.from(Buffer.from(appSecrets.responsePublicKey, "hex"));
  const verifyKey = await webcrypto.subtle.importKey(
    "raw",
    publicRaw,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"]
  );
  const digestForSignature = await sha256hex(text);
  const validSignature = signature
    ? await webcrypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      verifyKey,
      Uint8Array.from(Buffer.from(signature, "base64")),
      encoder.encode(`${nonce}.${timestamp}.${digestForSignature}`)
    )
    : false;

  let payload = null;
  try {
    payload = JSON.parse(text);
  } catch {
    payload = text;
  }
  return { status: response.status, signature: validSignature, payload };
}

const health = await fetch(`${BASE}/api/v2/health`).then((response) => response.json());
console.log("health", health);

const feed = await signedRequest("GET", "/api/v2/feed");
console.log("feed", feed.status, "signature", feed.signature, "packages", feed.payload?.count);

const adminHeaders = {
  "X-Admin-Token": "jvztxn",
  "Content-Type": "application/json"
};
const key = `XTRM-${randomHex(3).toUpperCase()}-${randomHex(3).toUpperCase()}`;
const created = await fetch(`${BASE}/api/generate`, {
  method: "POST",
  headers: adminHeaders,
  body: JSON.stringify({ key, days: 1, max_devices: 1, note: "v2 smoke test" })
}).then((response) => response.json());
console.log("generated", created);

const validated = await signedRequest("POST", "/api/v2/validate", {
  key,
  deviceId: DEVICE,
  projectId: appSecrets.projectId
});
console.log("validate", validated.status, "signature", validated.signature, validated.payload?.valid, validated.payload?.token?.slice(0, 12));

if (validated.payload?.token) {
  const job = await signedRequest("POST", "/api/v2/patches", {
    patchId: "smoke-test",
    file: "smoke.xpatch",
    sha256: "0".repeat(64),
    direction: "apply",
    backend: "kernel"
  }, validated.payload.token);
  console.log("job", job.status, "signature", job.signature, job.payload);
}

const replay = await signedRequest("POST", "/api/v2/validate", { key, deviceId: DEVICE });
console.log("second validate (new nonce)", replay.status, replay.signature, replay.payload?.valid);
