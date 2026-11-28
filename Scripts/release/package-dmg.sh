#!/usr/bin/env bash
# Builds the installation DMG from the signed dist/MacSnip.app and signs it.
# ALLOW_UNSIGNED=1 packages a build without Developer ID as "...-unsigned.dmg" (testing only).
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
[ -d "$APP" ] || die "$APP not found (run: make build-release sign)"
codesign --verify --deep --strict "$APP" || die "application signature is invalid"
if [ "${ALLOW_UNSIGNED:-0}" != 1 ]; then
  info="$(signature_info "$APP")"
  { has_line "$info" "^Authority=Developer ID Application: " && has_line "$info" "^Timestamp="; } \
    || die "application is not Developer ID signed (run: make sign)"
  require_distribution_identity
fi
DMG="$(default_dmg)"
mkdir -p "$BUILD_DIR"
WORK="$(mktemp -d "$BUILD_DIR/dmg.XXXXXX")"
trap 'rm -rf "${WORK:?}"' EXIT
mkdir "$WORK/stage" "$WORK/icon.iconset"
ditto "$APP" "$WORK/stage/$APP_NAME.app"

ICONS="$ROOT/Sources/MacSnip/Resources/Assets.xcassets/AppIcon.appiconset"
for s in 16 32 128 256 512; do
  cp "$ICONS/icon_$s@1x.png" "$WORK/icon.iconset/icon_${s}x$s.png"
  cp "$ICONS/icon_$s@2x.png" "$WORK/icon.iconset/icon_${s}x$s@2x.png"
done
iconutil -c icns "$WORK/icon.iconset" -o "$WORK/volume.icns"

rm -f "${DMG:?}" "${DMG:?}.sha256"
VOLUME="$APP_NAME $VERSION"
LAYOUT="plain"
if command -v create-dmg >/dev/null && create-dmg --volname "$VOLUME" --volicon "$WORK/volume.icns" \
    --window-size 560 360 --icon-size 112 --icon "$APP_NAME.app" 150 170 --app-drop-link 410 170 \
    --hide-extension "$APP_NAME.app" --no-internet-enable --hdiutil-quiet \
    "$DMG" "$WORK/stage" >"$BUILD_DIR/create-dmg.log" 2>&1; then
  LAYOUT="create-dmg Finder layout"
else
  echo "warning: Finder layout unavailable (see $BUILD_DIR/create-dmg.log); creating a plain DMG" >&2
  rm -f "${DMG:?}"
  ln -s /Applications "$WORK/stage/Applications"
  hdiutil create -volname "$VOLUME" -srcfolder "$WORK/stage" -ov -format UDZO "$DMG" >/dev/null
fi
if [ "${ALLOW_UNSIGNED:-0}" != 1 ]; then
  codesign --force --timestamp --sign "$FINGERPRINT" "$DMG"
  codesign --verify --strict --verbose=2 "$DMG"
fi
hdiutil verify "$DMG" >/dev/null 2>&1 || die "DMG verification failed"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG")" >"$(basename "$DMG").sha256")
echo "Created $DMG ($LAYOUT)"
