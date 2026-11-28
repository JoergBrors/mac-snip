#!/usr/bin/env bash
# Complete local production release. Stops at the first failure. Publishes nothing.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
"$ROOT/Scripts/release/doctor.sh"
"$ROOT/Scripts/release/signing-check.sh"
# Fail before building if the result could not be notarized anyway.
notary_check || die "release requires notarization credentials (see above)"
"$ROOT/Scripts/test.sh" unit
rm -f "${DIST_DIR:?}"/*.pkg "${DIST_DIR:?}"/*.pkg.sha256
"$ROOT/Scripts/build.sh" Release
"$ROOT/Scripts/release/sign.sh"
"$ROOT/Scripts/release/notarize.sh" "$APP" # staple the app before it is packaged
"$ROOT/Scripts/release/package-dmg.sh"
"$ROOT/Scripts/release/notarize.sh"
"$ROOT/Scripts/release/package-pkg.sh"
PKG="$DIST_DIR/$APP_NAME-$VERSION-$(arch_label "$APP").pkg"
[ ! -f "$PKG" ] || "$ROOT/Scripts/release/notarize.sh" "$PKG"
"$ROOT/Scripts/release/verify.sh"
echo "Release complete (nothing published). Publish after approval with: make publish"
