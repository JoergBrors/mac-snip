# shellcheck shell=bash disable=SC2034
# Shared settings for the build scripts (sourced, not executed).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
APP_NAME="MacSnip"
# The ".noindex" suffix keeps Spotlight (and the Apps view) from listing intermediate app copies.
BUILD_DIR="$ROOT/build.noindex"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
DIST_DIR="$ROOT/dist"
VERSION="$(sed -n 's/.*MARKETING_VERSION: *"\([^"]*\)".*/\1/p' project.yml)"
UNIVERSAL="${UNIVERSAL:-0}"
if [ "$UNIVERSAL" = "1" ]; then ARCH_LABEL="universal"; else ARCH_LABEL="arm64"; fi
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION-$ARCH_LABEL.dmg"

# Removes app bundles below a directory from the LaunchServices database.
unregister_apps() {
  [ -d "$1" ] || return 0
  find "$1" -name '*.app' -type d -prune -exec "$LSREGISTER" -u {} \; >/dev/null 2>&1 || true
}
die() { echo "error: $*" >&2; exit 1; }
require() { command -v "$1" >/dev/null 2>&1 || die "$1 not found. $2"; }
