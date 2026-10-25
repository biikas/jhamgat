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
COPYFILE_DISABLE=1 tar --no-xattrs -C .deploy -czf /tmp/jhamgat-site.tgz .
scp -q /tmp/jhamgat-site.tgz "$SERVER":/tmp/
ssh "$SERVER" 'bash -s' <<'REMOTE'
set -e
cd ~/jhamgat-site
TS=$(date +%Y%m%d-%H%M%S)
mkdir -p releases/$TS && tar -C releases/$TS -xzf /tmp/jhamgat-site.tgz && rm /tmp/jhamgat-site.tgz
ln -sfn releases/$TS current
ls -1dt releases/* | tail -n +4 | xargs -r rm -rf   # keep the last 3
pm2 startOrReload current/ecosystem.config.cjs --update-env >/dev/null
pm2 save >/dev/null
sleep 3
curl -s -o /dev/null -w "jhamgat.com on the server: HTTP %{http_code}\n" http://127.0.0.1:3100/
REMOTE
rm -rf .deploy /tmp/jhamgat-site.tgz
