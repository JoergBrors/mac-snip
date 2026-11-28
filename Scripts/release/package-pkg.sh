#!/usr/bin/env bash
# Optional signed installer package. Skipped (successfully) without a Developer ID Installer identity.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
status=0
FP="$(identity_fingerprint "Developer ID Installer" "$APPLE_DISTRIBUTION_TEAM_ID" "${APPLE_INSTALLER_IDENTITY:-}")" || status=$?
if [ "$status" = 1 ]; then
  echo "PKG SKIPPED: no valid 'Developer ID Installer' certificate for team $APPLE_DISTRIBUTION_TEAM_ID (see docs/SIGNING.md)."
  exit 0
fi
[ "$status" = 0 ] || exit "$status"
verify_identity "$FP" "$APPLE_DISTRIBUTION_TEAM_ID" basic || die "installer identity failed validation"
[ -d "$APP" ] || die "$APP not found"
info="$(signature_info "$APP")"
has_line "$info" "^Authority=Developer ID Application: " || die "application is not Developer ID signed (run: make sign)"
PKG="$DIST_DIR/$APP_NAME-$VERSION-$(arch_label "$APP").pkg"
mkdir -p "$BUILD_DIR"
UNSIGNED="$BUILD_DIR/unsigned.pkg"
productbuild --component "$APP" /Applications "$UNSIGNED" >/dev/null
rm -f "${PKG:?}"
productsign --timestamp --sign "$FP" "$UNSIGNED" "$PKG" >/dev/null
rm -f "${UNSIGNED:?}"
pkgutil --check-signature "$PKG"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$PKG")" >"$(basename "$PKG").sha256")
echo "Created $PKG"
