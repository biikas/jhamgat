#!/usr/bin/env bash
# Signed + notarized Mac build: no "could not verify" warning for customers.
# Needs (once): an Apple Developer Program membership, a "Developer ID Application" certificate in this Mac's
# Keychain, and an App Store Connect API key (.p8). Then set:
#   export APPLE_API_KEY=/path/to/AuthKey_XXXXXXXXXX.p8
#   export APPLE_API_KEY_ID=XXXXXXXXXX
#   export APPLE_API_ISSUER=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
# and run: ./release-mac.sh
set -euo pipefail
cd "$(dirname "$0")"
if ! security find-identity -v -p codesigning | grep -q "Developer ID Application"; then
  echo "No 'Developer ID Application' certificate in the Keychain. See the comments at the top of this file." >&2
  exit 1
fi
: "${APPLE_API_KEY:?set APPLE_API_KEY}" "${APPLE_API_KEY_ID:?set APPLE_API_KEY_ID}" "${APPLE_API_ISSUER:?set APPLE_API_ISSUER}"
node build-renderer.mjs
npx electron-builder --mac dmg --arm64 --x64 --publish never \
  -c.mac.identity=null \
  -c.mac.hardenedRuntime=true \
  -c.mac.gatekeeperAssess=false \
  -c.mac.entitlements=build/entitlements.mac.plist \
  -c.mac.entitlementsInherit=build/entitlements.mac.plist \
  -c.mac.notarize=true
for f in dist/*.dmg; do
  xcrun stapler validate "$f" >/dev/null 2>&1 || xcrun stapler staple "$f"
done
spctl -a -vv -t install dist/*.dmg 2>&1 | grep -E "accepted|rejected|source"
