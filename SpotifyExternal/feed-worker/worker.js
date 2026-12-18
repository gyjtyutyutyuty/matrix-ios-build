// Public, signed patch feed for Spotify External.
//
// The IPA no longer carries the .TRYSTORE packages. This Worker serves the
// manifest and the package blobs from KV; the manifest carries an Ed25519
// signature in `x-trystore-signature` verified against the public key pinned
// in the app. Packages keep their own content keys so the client can decode
// them without a licence or a wrapped bundle key.

const MANIFEST_KEY = "spotify-external/manifest.json";
const MANIFEST_SIGNATURE_KEY = "spotify-external/manifest.sig";
const PATCH_PREFIX = "spotify-external/patches/";
const MAX_PACKAGE_BYTES = 8 * 1024 * 1024;
const FILE_NAME = /^[A-Za-z0-9 ._()\-]+\.(?:trystore|3105)$/i;

const json = (data, status = 200, headers = {}) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
      ...headers,
    },
  });

const bad = (error, status = 404) => json({ error }, status);

const hex = (bytes) =>
  [...new Uint8Array(bytes)].map((byte) => byte.toString(16).padStart(2, "0")).join("");

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "GET" && request.method !== "HEAD") {
      return json({ error: "method_not_allowed" }, 405, { allow: "GET, HEAD" });
    }

    if (url.pathname === "/health") {
      return json({ status: "ok", service: "spotify-external-feed" });
    }

    if (url.pathname === "/api/patches/trystore/manifest.json") {
      const [body, signature] = await Promise.all([
        env.PATCHES.get(MANIFEST_KEY, "arrayBuffer"),
        env.PATCHES.get(MANIFEST_SIGNATURE_KEY),
      ]);
      const signed = String(signature || "").trim();
      if (!body || !/^[A-Za-z0-9_-]{86}$/.test(signed)) {
        return bad("feed_unavailable", 503);
      }
      return new Response(request.method === "HEAD" ? null : body, {
        status: 200,
        headers: {
          "content-type": "application/json; charset=utf-8",
          "content-length": String(body.byteLength),
          "cache-control": "no-store",
          "x-trystore-signature": signed,
          "x-content-type-options": "nosniff",
        },
      });
    }

    if (url.pathname.startsWith("/patches/trystore/")) {
      const raw = url.pathname.slice("/patches/trystore/".length);
      if (!raw || raw.includes("/")) return bad("not_found");
      let file;
      try {
        file = decodeURIComponent(raw);
      } catch {
        return bad("not_found");
      }
      if (!FILE_NAME.test(file) || file.length > 120) return bad("not_found");

      const blob = await env.PATCHES.get(PATCH_PREFIX + file, "arrayBuffer");
      if (!blob) return bad("not_found");
      if (blob.byteLength > MAX_PACKAGE_BYTES) return bad("package_too_large", 500);

      const digest = hex(await crypto.subtle.digest("SHA-256", blob));
      const requested = url.searchParams.get("v");
      if (requested && requested.toLowerCase() !== digest) {
        return bad("digest_mismatch", 409);
      }
      return new Response(request.method === "HEAD" ? null : blob, {
        status: 200,
        headers: {
          "content-type": "application/octet-stream",
          "content-length": String(blob.byteLength),
          "cache-control": "public, max-age=300",
          etag: `"${digest}"`,
          "x-content-type-options": "nosniff",
        },
      });
    }

    return bad("not_found");
  },
};
