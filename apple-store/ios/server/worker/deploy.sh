#!/usr/bin/env bash
# Deploy the NEXIUM edge worker with the right account files.
# Usage: ./deploy.sh   (from apple-store/ios/server/worker)
set -euo pipefail

cd "$(dirname "$0")"
export WRANGLER_HIDE_BANNER=true
export WRANGLER_SEND_METRICS=false

CONFIG="wrangler.toml"
NAME="nexium-edge"

if ! node --check src/index.js; then
  echo "syntax error in src/index.js" >&2
  exit 1
fi

# Secrets are pushed only when the local files exist; CI can skip them.
if [ -f ../../secrets/license_pkcs8.b64 ]; then
  wrangler secret put LICENSE_PRIVATE_KEY --config "$CONFIG" --name "$NAME" \
    < ../../secrets/license_pkcs8.b64
fi

if [ -f ../../secrets/feed_admin.token ]; then
  wrangler secret put FEED_ADMIN_TOKEN --config "$CONFIG" --name "$NAME" \
    < ../../secrets/feed_admin.token
fi

wrangler deploy --config "$CONFIG"

echo
echo "publish the feed:"
echo "  TOKEN=\$(cat ../../secrets/feed_admin.token)"
echo "  curl -X POST https://$NAME.burgoajustin.workers.dev/api/v2/feed \\"
echo "    -H \"X-Nexium-Admin: \$TOKEN\" --data @feed.json"
