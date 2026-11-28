#!/usr/bin/env bash
# Notarizes and staples the DMG. Credentials come only from the environment / Keychain:
#   NOTARY_PROFILE                         (created with: xcrun notarytool store-credentials)
# or NOTARY_KEY (path to .p8), NOTARY_KEY_ID, NOTARY_ISSUER_ID
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"
DMG="${1:-$DMG_PATH}"
[ -f "$DMG" ] || die "$DMG not found. Run 'make dmg' first."
if [ -n "${NOTARY_PROFILE:-}" ]; then
  AUTH=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${NOTARY_KEY:-}" ] && [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER_ID:-}" ]; then
  AUTH=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
else
  echo "Notarization SKIPPED: no credentials configured. $DMG is not notarized."
  exit 0
fi
codesign -dv --verbose=2 "$DIST_DIR/$APP_NAME.app" 2>&1 | grep -q "Authority=Developer ID Application" \
  || die "notarization requires a Developer ID signed build (set CODESIGN_IDENTITY)"
OUT="$(xcrun notarytool submit "$DMG" "${AUTH[@]}" --wait)"
echo "$OUT"
echo "$OUT" | grep -q "status: Accepted" || die "notarization was not accepted"
xcrun stapler staple "$DMG"
(cd "$(dirname "$DMG")" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo "Notarized and stapled: $DMG"
