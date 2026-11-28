#!/usr/bin/env bash
# Writes a cask from validated values. Values come from options, the environment or config/homebrew.env.
#
# Usage: generate-homebrew-cask.sh [--metadata file] [--output file] [--version V] [--sha256 HEX] [--url URL]
#        [--arch arm64|x86_64|universal] [--min-macos N] [--token T] [--app-name N] [--bundle-id ID]
#        [--description TEXT] [--homepage URL] [--repository owner/name] [--dry-run]
# --metadata reads the file written by verify-public-release.sh. --dry-run prints instead of writing.
# shellcheck source=Scripts/release/homebrew-lib.sh
source "$(dirname "$0")/homebrew-lib.sh"
OUTPUT=""; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --metadata) HOMEBREW_CONFIG="$2" load_homebrew_config; shift 2 ;;
    --output) OUTPUT="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    --sha256) SHA256="$2"; shift 2 ;;
    --url) DOWNLOAD_URL="$2"; shift 2 ;;
    --arch) RELEASE_ARCH="$2"; shift 2 ;;
    --min-macos) MIN_MACOS="$2"; shift 2 ;;
    --token) HOMEBREW_CASK_NAME="$2"; shift 2 ;;
    --app-name) APP_NAME="$2"; shift 2 ;;
    --bundle-id) APP_BUNDLE_ID="$2"; shift 2 ;;
    --description) APP_DESCRIPTION="$2"; shift 2 ;;
    --homepage) APP_HOMEPAGE="$2"; shift 2 ;;
    --repository) APP_REPOSITORY="$2"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    *) die "unknown option $1" ;;
  esac
done
load_homebrew_config
for name in VERSION SHA256 DOWNLOAD_URL RELEASE_ARCH MIN_MACOS HOMEBREW_CASK_NAME APP_NAME APP_BUNDLE_ID \
            APP_DESCRIPTION APP_HOMEPAGE APP_REPOSITORY; do
  [ -n "${!name:-}" ] || die "$name is not set"
done
check_version "$VERSION"; check_sha256 "$SHA256"; check_url "$DOWNLOAD_URL"; check_arch "$RELEASE_ARCH"
check_token "$HOMEBREW_CASK_NAME"; check_app_name "$APP_NAME"; check_bundle_id "$APP_BUNDLE_ID"
check_text "$APP_DESCRIPTION"; check_url "$APP_HOMEPAGE"; check_repository "$APP_REPOSITORY"
check "minimum macOS" "$MIN_MACOS" '^[0-9]+(\.[0-9]+)*$'
[[ "$DOWNLOAD_URL" == "https://github.com/$APP_REPOSITORY/releases/download/v$VERSION/"* ]] \
  || die "the URL is not an asset of release v$VERSION of $APP_REPOSITORY"
# Express the version through interpolation so that livecheck and bumps work.
PLACEHOLDER='#{version}'
URL_TEMPLATE="${DOWNLOAD_URL//$VERSION/$PLACEHOLDER}"
SYMBOL="$(macos_symbol "$MIN_MACOS")"

render() {
  printf 'cask "%s" do\n' "$HOMEBREW_CASK_NAME"
  printf '  version "%s"\n' "$VERSION"
  printf '  sha256 "%s"\n\n' "$SHA256"
  printf '  url "%s"\n' "$URL_TEMPLATE"
  printf '  name "%s"\n' "$APP_NAME"
  printf '  desc "%s"\n' "$APP_DESCRIPTION"
  printf '  homepage "%s"\n\n' "$APP_HOMEPAGE"
  printf '  livecheck do\n    url :url\n    strategy :github_latest\n  end\n\n'
  case "$RELEASE_ARCH" in
    arm64) printf '  depends_on arch: :arm64\n' ;;
    x86_64) printf '  depends_on arch: :x86_64\n' ;;
  esac
  if [ -n "$SYMBOL" ]; then printf '  depends_on macos: :%s\n' "$SYMBOL"; else printf '  depends_on :macos\n'; fi
  printf '\n  app "%s.app"\n\n' "$APP_NAME"
  # Only quits the running app. Settings, history and screenshots are never removed.
  printf '  uninstall quit: "%s"\n' "$APP_BUNDLE_ID"
  printf 'end\n'
}
if [ "$DRY" = 1 ] || [ -z "$OUTPUT" ]; then render; else
  mkdir -p "$(dirname "$OUTPUT")"
  render >"$OUTPUT"
  echo "Wrote $OUTPUT"
fi
