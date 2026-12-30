#!/usr/bin/env bash
# Builds Jhamgat Web and ships it to the server (~/jhamgat-web), where pm2 runs it on 127.0.0.1:3200
# behind the Cloudflare tunnel (web.jhamgat.com). ~/jhamgat-web/.env (WEB_PROXY_SECRET) stays on the server.
set -euo pipefail
cd "$(dirname "$0")/.."
SERVER=${SERVER:-mbank@172.16.56.111}
FLUTTER=${FLUTTER:-$HOME/development/flutter/bin/flutter}
# The phone app compiled for the browser (WebAssembly + skwasm, with a JavaScript fallback for older browsers).
# Each build lives in public/app/<version>/ so its files can be cached forever; /app serves the current one.
# The previous build stays too, so tabs opened before the deploy can still load what they need.
V=$(date +%Y%m%d%H%M%S)
(cd ../mobile && "$FLUTTER" build web --wasm --release --no-web-resources-cdn --base-href "/app/$V/" -o "build/web-$V")
mkdir -p public/app
find public/app -mindepth 1 -maxdepth 1 ! -name "$(cat public/app/VERSION 2>/dev/null || echo none)" -exec rm -rf {} +
mv "../mobile/build/web-$V" "public/app/$V"
echo "$V" > public/app/VERSION
npm run build
rm -rf .deploy && mkdir -p .deploy/.next
cp -R .next/standalone/. .deploy/
cp -R .next/static .deploy/.next/static
mkdir -p .deploy/public
cp -R public/. .deploy/public/
cp deploy/ecosystem.config.cjs .deploy/
COPYFILE_DISABLE=1 tar --no-xattrs -C .deploy -czf /tmp/jhamgat-web.tgz .
scp -q /tmp/jhamgat-web.tgz "$SERVER":/tmp/
ssh "$SERVER" 'bash -s' <<'REMOTE'
set -e
cd ~/jhamgat-web
TS=$(date +%Y%m%d-%H%M%S)
mkdir -p releases/$TS && tar -C releases/$TS -xzf /tmp/jhamgat-web.tgz && rm /tmp/jhamgat-web.tgz
ln -sfn releases/$TS current
ls -1dt releases/* | tail -n +4 | xargs -r rm -rf   # keep the last 3
pm2 delete jhamgat-web >/dev/null 2>&1 || true
pm2 start current/ecosystem.config.cjs >/dev/null
pm2 save >/dev/null
sleep 3
curl -s -o /dev/null -w "Jhamgat Web on the server: HTTP %{http_code}\n" http://127.0.0.1:3200/
REMOTE
rm -rf .deploy /tmp/jhamgat-web.tgz
