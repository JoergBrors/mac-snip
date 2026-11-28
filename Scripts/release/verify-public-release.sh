#!/usr/bin/env bash
# Verifies a *published* GitHub release by downloading it anonymously, like a user would.
#
# Usage: verify-public-release.sh [--tag vX.Y.Z] [--out metadata-file] [--expected-sha256 HEX]
# Settings (config/homebrew.env or environment): APP_REPOSITORY APP_NAME APP_BUNDLE_ID APPLE_TEAM_ID RELEASE_ARCH
# Without --tag the latest stable release is used. Drafts and prereleases are rejected unless ALLOW_PRERELEASE=1.
# The metadata file (KEY=VALUE) contains only validated values.
# shellcheck source=Scripts/release/homebrew-lib.sh
source "$(dirname "$0")/homebrew-lib.sh"
load_homebrew_config
TAG=""; OUT=""; EXPECTED=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --expected-sha256) EXPECTED="$2"; shift 2 ;;
    *) die "unknown option $1" ;;
  esac
done
require curl; require python3
check_repository "$APP_REPOSITORY"; check_app_name "$APP_NAME"; check_bundle_id "$APP_BUNDLE_ID"; check_arch "$RELEASE_ARCH"
check "team ID" "$APPLE_TEAM_ID" '^[A-Z0-9]{10}$'

WORK="$(mktemp -d)"
MOUNT="$WORK/mount"
cleanup() { hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || true; rm -rf "${WORK:?}"; }
trap cleanup EXIT

API="https://api.github.com/repos/$APP_REPOSITORY/releases"
if [ -n "$TAG" ]; then
  check tag "$TAG" '^v[0-9]+\.[0-9]+\.[0-9]+$'
  URL="$API/tags/$TAG"
else
  URL="$API/latest"
fi
# A token (if present) only raises the API rate limit; the download below is always anonymous.
AUTH=()
[ -n "${GITHUB_API_TOKEN:-}" ] && AUTH=(-H "Authorization: Bearer $GITHUB_API_TOKEN")
curl -fsSL --retry 3 -H 'Accept: application/vnd.github+json' ${AUTH[@]+"${AUTH[@]}"} "$URL" -o "$WORK/release.json" \
  || die "no public release found at $URL"
json() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2],{"d":d}) or "")' "$WORK/release.json" "$1"; }
TAG="$(json 'd["tag_name"]')"
check tag "$TAG" '^v[0-9]+\.[0-9]+\.[0-9]+$'
VERSION="${TAG#v}"
[ "$(json 'not d["draft"] and "ok"')" = ok ] || die "$TAG is a draft"
if [ "${ALLOW_PRERELEASE:-0}" != 1 ]; then
  [ "$(json 'not d["prerelease"] and "ok"')" = ok ] || die "$TAG is a prerelease"
fi
DMG="$APP_NAME-$VERSION-$RELEASE_ARCH.dmg"
BASE="https://github.com/$APP_REPOSITORY/releases/download/$TAG"
check_url "$BASE/$DMG"
echo "Release $TAG: downloading $DMG anonymously"
curl -fsSL --retry 3 "$BASE/$DMG" -o "$WORK/$DMG" || die "asset $DMG is not publicly downloadable"
curl -fsSL --retry 3 "$BASE/SHA256SUMS.txt" -o "$WORK/SHA256SUMS.txt" || die "SHA256SUMS.txt is missing"

SHA="$(shasum -a 256 "$WORK/$DMG" | awk '{print $1}')"
PUBLISHED="$(awk -v f="$DMG" '{ n=$2; sub(/^[*]?(\.\/)?/, "", n); if (n==f) print $1 }' "$WORK/SHA256SUMS.txt")"
[ "$SHA" = "$PUBLISHED" ] || die "checksum mismatch: downloaded $SHA, published '${PUBLISHED}'"
API_DIGEST="$(python3 -I -c 'import json,sys; print(next((a.get("digest") or "" for a in json.load(open(sys.argv[1]))["assets"] if a["name"]==sys.argv[2]), ""))' "$WORK/release.json" "$DMG")"
[ -z "$API_DIGEST" ] || [ "$API_DIGEST" = "sha256:$SHA" ] || die "checksum differs from the GitHub asset digest"
[ -z "$EXPECTED" ] || [ "$SHA" = "$EXPECTED" ] || die "checksum differs from the expected value"
echo "Checksum verified: $SHA"

MIN_MACOS=""; ARCHS=""
if [ "$(uname -s)" = Darwin ]; then
  hdiutil verify "$WORK/$DMG" >/dev/null 2>&1 || die "DMG integrity check failed"
  codesign --verify --strict "$WORK/$DMG" || die "DMG signature is invalid"
  xcrun stapler validate "$WORK/$DMG" >/dev/null || die "no stapled notarization ticket"
  spctl --assess --type open --context context:primary-signature "$WORK/$DMG" || die "Gatekeeper rejects the DMG"
  mkdir "$MOUNT"
  hdiutil attach "$WORK/$DMG" -nobrowse -readonly -mountpoint "$MOUNT" -quiet
  APP="$MOUNT/$APP_NAME.app"
  [ -d "$APP" ] || die "$APP_NAME.app is not in the DMG"
  codesign --verify --deep --strict "$APP" || die "application signature is invalid"
  INFO="$(codesign --display --verbose=4 "$APP" 2>&1)"
  has() { grep -Eq -- "$1" <<<"$INFO"; }
  has "^Identifier=$APP_BUNDLE_ID\$" || die "unexpected bundle identifier"
  has "^TeamIdentifier=$APPLE_TEAM_ID\$" || die "unexpected team identifier"
  has '^Authority=Developer ID Application: ' || die "not signed with Developer ID Application"
  has 'flags=.*\(.*runtime.*\)' || die "Hardened Runtime is not enabled"
  has '^Timestamp=' || die "no secure timestamp"
  spctl --assess --type execute "$APP" || die "Gatekeeper rejects the application"
  plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
  [ "$(plist CFBundleShortVersionString)" = "$VERSION" ] || die "application version differs from the tag"
  MIN_MACOS="$(plist LSMinimumSystemVersion)"
  check "minimum macOS" "$MIN_MACOS" '^[0-9]+(\.[0-9]+)*$'
  ARCHS="$(lipo -archs "$APP/Contents/MacOS/$(plist CFBundleExecutable)")"
  case "$RELEASE_ARCH" in
    universal) [[ " $ARCHS " == *" arm64 "* && " $ARCHS " == *" x86_64 "* ]] || die "not universal: $ARCHS" ;;
    *) [ "$ARCHS" = "$RELEASE_ARCH" ] || die "architectures '$ARCHS' differ from $RELEASE_ARCH" ;;
  esac
  echo "Signature, notarization, Gatekeeper, version and architecture verified ($ARCHS, macOS $MIN_MACOS+)"
else
  [ "${CHECKSUM_ONLY:-0}" = 1 ] || die "full verification needs macOS (CHECKSUM_ONLY=1 to check the checksum only)"
fi

if [ -n "$OUT" ]; then
  {
    echo "RELEASE_TAG=$TAG"
    echo "VERSION=$VERSION"
    echo "DOWNLOAD_URL=$BASE/$DMG"
    echo "SHA256=$SHA"
    echo "RELEASE_ARCH=$RELEASE_ARCH"
    echo "MIN_MACOS=$MIN_MACOS"
    echo "VERIFIED_ARCHS=\"$ARCHS\""
  } >"$OUT"
fi
echo "Public release $TAG verified."
