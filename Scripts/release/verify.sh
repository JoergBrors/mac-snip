#!/usr/bin/env bash
# Verifies the release DMG (including the app inside it) and writes RELEASE-REPORT.md, SHA256SUMS.txt and
# notarization/verification.log from the results of this run. Exit 1 unless every mandatory check passes.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
DMG="${1:-$(default_dmg)}"
[ -f "$DMG" ] || die "$DMG not found (run: make dmg)"
mkdir -p "$NOTARY_DIR" "$BUILD_DIR"
LOG="$NOTARY_DIR/verification.log"
REPORT="$DIST_DIR/RELEASE-REPORT.md"
: >"$LOG"
ROWS=""
failed=0
row() { ROWS="$ROWS| $1 | $2 |"$'\n'; printf '  %-6s %s\n' "$2" "$1"; }
check() { # check "label" command...
  local label="$1"; shift
  { echo "### $label"; echo "\$ $*"; } >>"$LOG"
  if "$@" >>"$LOG" 2>&1; then row "$label" PASS; else row "$label" FAIL; failed=1; fi
  echo >>"$LOG"
}

MOUNT="$(mktemp -d "$BUILD_DIR/mount.XXXXXX")"
cleanup() { hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || true; rmdir "$MOUNT" 2>/dev/null || true; }
trap cleanup EXIT

echo "Verifying $(basename "$DMG")"
check "DMG integrity" hdiutil verify "$DMG"
check "DMG signature" codesign --verify --strict --verbose=2 "$DMG"
DMG_INFO="$(signature_info "$DMG" || true)"
check "DMG: Developer ID and team" has_line "$DMG_INFO" "^TeamIdentifier=$APPLE_DISTRIBUTION_TEAM_ID$"
check "DMG: secure timestamp" has_line "$DMG_INFO" "^Timestamp="
check "DMG mounts" hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$MOUNT"
APP_IN="$MOUNT/$APP_NAME.app"
PLIST="$APP_IN/Contents/Info.plist"
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST" 2>/dev/null || true; }
check "Bundle structure and Applications link" test -x "$APP_IN/Contents/MacOS/$APP_NAME" -a -f "$PLIST" -a -L "$MOUNT/Applications"
check "Bundle identifier $BUNDLE_ID" test "$(plist CFBundleIdentifier)" = "$BUNDLE_ID"
check "Version $VERSION" test "$(plist CFBundleShortVersionString)" = "$VERSION"
ARCHS="$(lipo -archs "$APP_IN/Contents/MacOS/$APP_NAME" 2>/dev/null || echo unknown)"
case "$DMG" in *-universal*) WANT="x86_64 arm64" ;; *) WANT="arm64" ;; esac
check "Architecture matches file name ($ARCHS)" test "$ARCHS" = "$WANT"
check "App code signature (deep, strict)" codesign --verify --deep --strict --verbose=4 "$APP_IN"
INFO="$(signature_info "$APP_IN" || true)"
echo "$INFO" >>"$LOG"
SIGNER="$(sed -n 's/^Authority=//p' <<<"$INFO" | sed -n 1p)"
TEAM="$(sed -n 's/^TeamIdentifier=//p' <<<"$INFO")"
check "Signing identity is Developer ID Application" has_line "$INFO" "^Authority=Developer ID Application: "
check "Team ID $APPLE_DISTRIBUTION_TEAM_ID" test "$TEAM" = "$APPLE_DISTRIBUTION_TEAM_ID"
check "Certificate chain to Apple Root CA" has_line "$INFO" "^Authority=Apple Root CA$"
check "Developer ID requirement" codesign --verify -R="anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13]" "$APP_IN"
check "Secure timestamp" has_line "$INFO" "^Timestamp="
check "Hardened Runtime" has_line "$INFO" "flags=.*\(.*runtime.*\)"
ENT="$(codesign --display --entitlements - "$APP_IN" 2>/dev/null || true)"
{ echo "### Entitlements"; echo "${ENT:-(none)}"; } >>"$LOG"
no_dev_entitlements() { [ -d "$APP_IN" ] && ! has_line "$ENT" "get-task-allow|com\.apple\.security\.cs\."; }
check "No development or exception entitlements" no_dev_entitlements
check "Camera entitlement present" has_line "$ENT" "com\.apple\.security\.device\.camera"
check "Stapled notarization ticket (DMG)" xcrun stapler validate "$DMG"
check "Stapled notarization ticket (app)" xcrun stapler validate "$APP_IN"
check "Gatekeeper accepts DMG" spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG"
check "Gatekeeper accepts app" spctl --assess --type execute --verbose=4 "$APP_IN"
if command -v syspolicy_check >/dev/null; then
  check "syspolicy_check distribution" syspolicy_check distribution "$APP_IN"
fi

DIGEST="$(shasum -a 256 "$DMG" | awk '{print $1}')"
SUBMISSION="none recorded for this file"
NOTARY_STATE="not verified"
if [ -f "$NOTARY_DIR/submission.json" ]; then
  read -r sid state sha < <(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("id","-"), d.get("status","-").replace(" ","_"), d.get("stapledSha256","-"))' "$NOTARY_DIR/submission.json" 2>/dev/null || echo "- - -")
  if [ "$sha" = "$DIGEST" ]; then SUBMISSION="$sid"; NOTARY_STATE="$state"; fi
fi
check "Notarization accepted for this exact file" test "$NOTARY_STATE" = "Accepted"

artifacts=("$(basename "$DMG")")
PKG="${DMG%.dmg}.pkg"
if [ -f "$PKG" ]; then
  check "PKG signature" pkgutil --check-signature "$PKG"
  check "PKG stapled" xcrun stapler validate "$PKG"
  check "Gatekeeper accepts PKG" spctl --assess --type install --verbose=4 "$PKG"
  artifacts+=("$(basename "$PKG")")
fi
VERDICT="RELEASABLE"; [ "$failed" = 0 ] || VERDICT="NOT RELEASABLE"
DIRTY=""; [ -z "$(git status --porcelain)" ] || DIRTY=" (working tree has uncommitted changes)"
{
  echo "# MacSnip release report"
  echo
  echo "**Verdict: $VERDICT**"
  echo
  echo "| Item | Value |"
  echo "| --- | --- |"
  echo "| Version | $VERSION |"
  echo "| Report date (UTC) | $(date -u +%Y-%m-%dT%H:%M:%SZ) |"
  echo "| DMG file date (UTC) | $(date -u -r "$(stat -f %m "$DMG")" +%Y-%m-%dT%H:%M:%SZ) |"
  echo "| Git commit | $(git rev-parse HEAD)$DIRTY |"
  echo "| Artifact | $(basename "$DMG") |"
  echo "| Architecture | $ARCHS |"
  echo "| Signing identity | ${SIGNER:-ad-hoc or unknown} |"
  echo "| Team ID | ${TEAM:-none} |"
  echo "| Notarization submission ID | $SUBMISSION |"
  echo "| Notarization result | $NOTARY_STATE |"
  echo "| SHA-256 | \`$DIGEST\` |"
  echo
  echo "## Checks"
  echo
  echo "| Check | Result |"
  echo "| --- | --- |"
  printf '%s' "$ROWS"
  echo
  echo "## Known limitations"
  echo
  echo "- These checks do not execute the app. x86_64 code is not run by this process."
  echo "- Functional limitations: see IMPLEMENTATION_STATUS.md."
} >"$REPORT"
(cd "$DIST_DIR" && shasum -a 256 "${artifacts[@]}" >SHA256SUMS.txt)
echo "$VERDICT. Report: $REPORT"
[ "$failed" = 0 ]
