#!/usr/bin/env bash
# Installs dist/MacSnip.app into /Applications, or ~/Applications when that is not writable.
# Override with INSTALL_DIR=/some/dir. Never uses sudo.
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"
APP="$DIST_DIR/$APP_NAME.app"
[ -d "$APP" ] || die "$APP not found. Run 'make release' first."
TARGET_DIR="${INSTALL_DIR:-/Applications}"
if [ -z "${INSTALL_DIR:-}" ] && [ ! -w "$TARGET_DIR" ]; then
  TARGET_DIR="$HOME/Applications"
  echo "/Applications is not writable; installing into $TARGET_DIR instead."
fi
mkdir -p "$TARGET_DIR"
if pgrep -x "$APP_NAME" >/dev/null; then
  echo "Quitting the running $APP_NAME..."
  pkill -x "$APP_NAME" || true
fi
rm -rf "${TARGET_DIR:?}/$APP_NAME.app"
ditto "$APP" "$TARGET_DIR/$APP_NAME.app"
# Keep exactly one launchable copy: drop the staging bundle in dist/.
unregister_apps "$DIST_DIR"
unregister_apps "$BUILD_DIR"
rm -rf "${DIST_DIR:?}/$APP_NAME.app"
"$LSREGISTER" -f "$TARGET_DIR/$APP_NAME.app"
echo "Installed $TARGET_DIR/$APP_NAME.app"
echo "Launch with: open \"$TARGET_DIR/$APP_NAME.app\""
