#!/usr/bin/env bash
# Usage: notarize.sh [MacSnip.app|artifact.dmg|artifact.pkg]   (default: the current DMG)
# Order for a release: app first (so the installed app carries its own ticket), then the DMG built from it.
# Submits, waits, requires "Accepted", staples and validates. Exit 2 = credentials missing.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
ARTIFACT="${1:-$(default_dmg)}"
[ -e "$ARTIFACT" ] || die "$ARTIFACT not found (run: make dmg)"
UPLOAD="$ARTIFACT"
case "$ARTIFACT" in
  *.app)
    info="$(signature_info "$ARTIFACT" || true)"
    { has_line "$info" "^Authority=Developer ID Application: " && has_line "$info" "^Timestamp="; } \
      || die "the app is not Developer ID signed (run: make sign)"
    RESULT="$NOTARY_DIR/submission-app.json" ;;
  *.dmg)
    info="$(signature_info "$ARTIFACT" || true)"
    { has_line "$info" "^Authority=Developer ID Application: " && has_line "$info" "^Timestamp="; } \
      || die "the DMG is not signed with Developer ID and a secure timestamp"
    RESULT="$NOTARY_DIR/submission.json" ;;
  *.pkg)
    info="$(pkgutil --check-signature "$ARTIFACT" || true)"
    has_line "$info" "Developer ID Installer" || die "the PKG is not Developer ID signed"
    RESULT="$NOTARY_DIR/submission-pkg.json" ;;
  *) die "unsupported artifact type" ;;
esac
if ! notary_check; then notary_help; echo "error: $ARTIFACT was NOT notarized" >&2; exit 2; fi

mkdir -p "$NOTARY_DIR"
rm -f "${RESULT:?}"
if [[ "$ARTIFACT" == *.app ]]; then # the notary service takes an archive; the ticket is stapled to the bundle
  mkdir -p "$BUILD_DIR"
  UPLOAD="$BUILD_DIR/$(basename "$ARTIFACT" .app)-notarize.zip"
  rm -f "${UPLOAD:?}"
  ditto -c -k --keepParent "$ARTIFACT" "$UPLOAD"
fi
echo "Submitting $(basename "$ARTIFACT") to Apple and waiting..."
status=0
xcrun notarytool submit "$UPLOAD" "${AUTH[@]}" --wait --output-format json >"$RESULT" || status=$?
json() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2],""))' "$RESULT" "$1" 2>/dev/null || true; }
ID="$(json id)"
STATE="$(json status)"
echo "Submission ID: ${ID:-unknown}   Status: ${STATE:-unknown}"
if [ "$status" != 0 ] || [ "$STATE" != "Accepted" ]; then
  if [ -n "$ID" ] && xcrun notarytool log "$ID" "${AUTH[@]}" "$NOTARY_DIR/log-$ID.json"; then
    echo "Apple's log: $NOTARY_DIR/log-$ID.json" >&2
  fi
  die "notarization was not accepted"
fi
xcrun stapler staple "$ARTIFACT"
xcrun stapler validate "$ARTIFACT"
if [[ "$ARTIFACT" == *.app ]]; then
  echo "Notarized and stapled: $ARTIFACT"
  exit 0
fi
(cd "$(dirname "$ARTIFACT")" && shasum -a 256 "$(basename "$ARTIFACT")" >"$(basename "$ARTIFACT").sha256")
# Remember which exact (stapled) file this submission belongs to.
python3 -I - "$RESULT" "$(basename "$ARTIFACT")" "$(shasum -a 256 "$ARTIFACT" | awk '{print $1}')" <<'PY'
import json, sys
path, name, digest = sys.argv[1:]
data = json.load(open(path))
data.update(artifact=name, stapledSha256=digest)
json.dump(data, open(path, "w"), indent=2)
PY
echo "Notarized and stapled: $ARTIFACT"
