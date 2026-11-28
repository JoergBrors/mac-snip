#!/usr/bin/env bash
# Signs dist/MacSnip.app for distribution: Developer ID, Hardened Runtime, secure timestamp.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
[ -d "$APP" ] || die "$APP not found (run: make build-release)"
MAIN="$APP/Contents/MacOS/$APP_NAME"
[ -z "$(find "$APP" -name '*.debug.dylib' -print -quit)" ] || die "this is a Debug build"
require_distribution_identity
SIGN=(codesign --force --options runtime --timestamp --sign "$FINGERPRINT")

# Nested code first, deepest paths first: loose Mach-O files, then enclosing bundles. Never --deep.
nested="$(
  {
    find "$APP/Contents" -type f ! -path "$MAIN" -print0 | while IFS= read -r -d '' f; do
      case "$(file -b "$f")" in (*Mach-O*) printf '%s\n' "$f" ;; esac
    done
    find "$APP/Contents" -type d \( -name '*.framework' -o -name '*.xpc' -o -name '*.appex' -o -name '*.app' \) -print
  } | awk -F/ '{print NF "\t" $0}' | sort -rn | cut -f2-
)"
if [ -n "$nested" ]; then
  while IFS= read -r item; do
    echo "Signing nested: ${item#"$APP"/}"
    "${SIGN[@]}" --preserve-metadata=entitlements "$item"
  done <<<"$nested"
else
  echo "No nested code."
fi
echo "Signing $APP"
"${SIGN[@]}" --entitlements "$ROOT/MacSnip.entitlements" "$APP"

codesign --verify --deep --strict --verbose=4 "$APP"
info="$(signature_info "$APP")"
echo "$info"
has_line "$info" "^Identifier=$BUNDLE_ID$" || die "unexpected bundle identifier"
has_line "$info" "^TeamIdentifier=$APPLE_DISTRIBUTION_TEAM_ID$" || die "unexpected TeamIdentifier"
has_line "$info" "^Authority=Developer ID Application: " || die "not signed with Developer ID Application"
has_line "$info" "flags=.*\(.*runtime.*\)" || die "Hardened Runtime is not enabled"
has_line "$info" "^Timestamp=" || die "no secure timestamp"
ent="$(codesign --display --entitlements - "$APP" 2>/dev/null || true)"
if has_line "$ent" "get-task-allow"; then die "get-task-allow present"; fi
echo "Signed and verified: $APP"
