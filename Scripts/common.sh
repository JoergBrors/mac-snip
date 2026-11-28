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
# Configuration: environment > config/signing.env > config/signing.env.example. Values are parsed, not executed.
load_config() {
  local file line key value
  for file in "$ROOT/config/signing.env" "$ROOT/config/signing.env.example"; do
    [ -f "$file" ] || continue
    while IFS= read -r line || [ -n "$line" ]; do
      [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?((APPLE|APP)_[A-Z_]+)=(.*)$ ]] || continue
      key="${BASH_REMATCH[2]}"; value="${BASH_REMATCH[4]}"
      value="${value%"${value##*[![:space:]]}"}"
      if [[ "$value" =~ ^\"(.*)\"$ ]]; then value="${BASH_REMATCH[1]}"; fi
      [ -n "${!key+set}" ] || export "$key=$value"
    done <"$file"
  done
}
load_config
# UNIVERSAL=1 is a shorthand for APP_ARCHITECTURE=universal.
if [ "${UNIVERSAL:-0}" = "1" ]; then APP_ARCHITECTURE=universal; fi
if [ "$APP_ARCHITECTURE" = "universal" ]; then UNIVERSAL=1; else UNIVERSAL=0; fi

# Removes app bundles below a directory from the LaunchServices database.
unregister_apps() {
  [ -d "$1" ] || return 0
  find "$1" -name '*.app' -type d -prune -exec "$LSREGISTER" -u {} \; >/dev/null 2>&1 || true
}
die() { echo "error: $*" >&2; exit 1; }
require() { command -v "$1" >/dev/null 2>&1 || die "$1 not found. $2"; }
