#!/usr/bin/env bash
# Builds jhamgat.com and ships it to the server (~/jhamgat-site), where pm2 runs it on 127.0.0.1:3100.
# The server's ~/jhamgat-site/.env (DATABASE_URL, UPLOAD_DIR, …) is kept as it is.
set -euo pipefail
cd "$(dirname "$0")/.."
SERVER=${SERVER:-mbank@172.16.56.111}
npx next build
rm -rf .deploy && mkdir -p .deploy
cp -R .next/standalone/. .deploy/
mkdir -p .deploy/.next .deploy/lib
cp -R .next/static .deploy/.next/static
cp -R public .deploy/public
cp lib/avatars.txt .deploy/lib/
cp deploy/ecosystem.config.cjs .deploy/
# The server is Linux x64: ship sharp's Linux build (news photos are resized with it) instead of this Mac's.
SHARP=$(grep -m1 '"version"' node_modules/sharp/package.json | cut -d'"' -f4)
rm -rf /tmp/sharp-linux && npm install --silent --no-save --no-package-lock --prefix /tmp/sharp-linux --os=linux --cpu=x64 --libc=glibc "sharp@$SHARP" >/dev/null
mkdir -p .deploy/node_modules/@img && cp -R /tmp/sharp-linux/node_modules/@img/. .deploy/node_modules/@img/ && rm -rf /tmp/sharp-linux
COPYFILE_DISABLE=1 tar --no-xattrs -C .deploy -czf /tmp/jhamgat-site.tgz .
scp -q /tmp/jhamgat-site.tgz "$SERVER":/tmp/
ssh "$SERVER" 'bash -s' <<'REMOTE'
set -e
cd ~/jhamgat-site
TS=$(date +%Y%m%d-%H%M%S)
mkdir -p releases/$TS && tar -C releases/$TS -xzf /tmp/jhamgat-site.tgz && rm /tmp/jhamgat-site.tgz
ln -sfn releases/$TS current
ls -1dt releases/* | tail -n +4 | xargs -r rm -rf   # keep the last 3
# A plain reload would keep running the previous release's folder: start the new one fresh.
pm2 delete jhamgat-site >/dev/null 2>&1 || true
pm2 start current/ecosystem.config.cjs >/dev/null
pm2 save >/dev/null
sleep 3
curl -s -o /dev/null http://127.0.0.1:3100/; sleep 4   # first hit refreshes the pre-built page from the database
curl -s -o /dev/null -w "jhamgat.com on the server: HTTP %{http_code}\n" http://127.0.0.1:3100/
pm2 describe jhamgat-site | grep -E "exec cwd" || true
REMOTE
rm -rf .deploy /tmp/jhamgat-site.tgz
