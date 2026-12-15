#!/usr/bin/env node
// Generates the worker signing key, client HMAC secret and the app secrets file.
// Usage: node make-keys.mjs
//
// Outputs:
//   cloudflare/worker-secrets.json  (private JWK + client secret, never commit)
//   xiter-ios/Tools/secrets.json    (public key + client secret for the app build)

import { webcrypto } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const workspace = path.resolve(here, "..");
const appRoot = path.join(workspace, "xiter-ios");

const keyPair = await webcrypto.subtle.generateKey(
  { name: "ECDSA", namedCurve: "P-256" },
  true,
  ["sign", "verify"]
);
const privateJwk = await webcrypto.subtle.exportKey("jwk", keyPair.privateKey);
const publicRaw = new Uint8Array(await webcrypto.subtle.exportKey("raw", keyPair.publicKey));
const secret = new Uint8Array(32);
webcrypto.getRandomValues(secret);

const hex = (bytes) => [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");

const workerSecrets = {
  signingKeyJwk: privateJwk,
  clientSecret: hex(secret)
};
fs.writeFileSync(
  path.join(here, "worker-secrets.json"),
  JSON.stringify(workerSecrets, null, 2) + "\n"
);
fs.writeFileSync(
  path.join(here, "signing-key.jwk"),
  JSON.stringify(privateJwk) + "\n"
);

const appSecretsPath = path.join(appRoot, "Tools", "secrets.json");
let appSecrets = {};
if (fs.existsSync(appSecretsPath)) {
  appSecrets = JSON.parse(fs.readFileSync(appSecretsPath, "utf8"));
}
appSecrets.apiBase ||= "https://xt-keys.burgoajustin.workers.dev";
appSecrets.validatePath = "/api/v2/validate";
appSecrets.jobPath = "/api/v2/patches";
appSecrets.statsPath = "/api/stats";
appSecrets.projectId ||= "x-terminio";
appSecrets.clientSecret = hex(secret);
appSecrets.responsePublicKey = hex(publicRaw);
appSecrets.requireSignedResponses = true;
fs.writeFileSync(appSecretsPath, JSON.stringify(appSecrets, null, 2) + "\n");

console.log(`public key: ${hex(publicRaw)}`);
console.log(`client secret written: ${workerSecrets.clientSecret.slice(0, 8)}…`);
console.log("restart the Xcode build so Secrets.generated.swift picks this up");
