#!/usr/bin/env bash
# Creates dist/MacSnip-<version>-<arch>.dmg and its SHA-256 file from a Release build.
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"
"$ROOT/Scripts/build.sh" Release
APP="$DIST_DIR/$APP_NAME.app"
STAGE="$(mktemp -d "$BUILD_DIR/dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG_PATH"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG_PATH" >/dev/null
if [ -n "${CODESIGN_IDENTITY:-}" ] && [ "$CODESIGN_IDENTITY" != "-" ]; then
  TIMESTAMP=()
  if security find-identity -p codesigning | LC_ALL=C grep -F "$CODESIGN_IDENTITY" | grep -q "Developer ID"; then
    TIMESTAMP=(--timestamp)
  fi
  codesign --sign "$CODESIGN_IDENTITY" ${TIMESTAMP[@]+"${TIMESTAMP[@]}"} "$DMG_PATH"
fi
hdiutil verify "$DMG_PATH" >/dev/null
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_PATH")" > "$(basename "$DMG_PATH").sha256")
echo "Created $DMG_PATH"
cat "$DMG_PATH.sha256"
