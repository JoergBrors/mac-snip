#!/usr/bin/env bash
# Usage: build.sh [Debug|Release]
# Environment:
#   UNIVERSAL=1                 build arm64 + x86_64
#   CODESIGN_IDENTITY="..."     override the local signing identity ("-" forces ad-hoc)
# Release is written to dist/MacSnip.app, Debug stays in build.noindex/Build/Products/Debug/.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/release/lib.sh"

CONFIG="${1:-Debug}"
case "$CONFIG" in Debug|Release) ;; *) die "configuration must be Debug or Release" ;; esac
"$ROOT/Scripts/generate-project.sh"

if [ "$UNIVERSAL" = "1" ]; then ARCHS_LIST="arm64 x86_64"; else ARCHS_LIST="arm64"; fi
IDENTITY="${CODESIGN_IDENTITY:-}"

# Debug with a development certificate: Xcode signs natively using the Debug settings in project.yml.
# Everything else compiles ad-hoc (works without any certificate) and is re-signed below.
NATIVE=0
SIGN_OVERRIDES=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= OTHER_CODE_SIGN_FLAGS=)
if [ "$CONFIG" = "Debug" ] && [ -z "$IDENTITY" ] \
   && identity_fingerprint "Apple Development" "$APPLE_DEVELOPMENT_TEAM_ID" "$APPLE_DEVELOPMENT_IDENTITY" >/dev/null; then
  NATIVE=1
  SIGN_OVERRIDES=(DEVELOPMENT_TEAM="$APPLE_DEVELOPMENT_TEAM_ID")
elif [ "$CONFIG" = "Release" ]; then
  SIGN_OVERRIDES+=(CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO) # no get-task-allow in Release
fi
# Local signature for non-native builds: development certificate or "MacSnip Local", else ad-hoc.
# The Developer ID signature is applied separately by Scripts/release/sign.sh.
if [ -z "$IDENTITY" ]; then
  IDENTITY="$(identity_fingerprint "Apple Development" "$APPLE_DEVELOPMENT_TEAM_ID" "$APPLE_DEVELOPMENT_IDENTITY" \
    || identity_fingerprint "MacSnip Local" "" "MacSnip Local" || echo -)"
fi

mkdir -p "$BUILD_DIR" "$DIST_DIR"
LOG="$BUILD_DIR/build-$CONFIG.log"
echo "Building $APP_NAME $VERSION ($CONFIG, $ARCHS_LIST)..."
if ! xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration "$CONFIG" \
    -derivedDataPath "$BUILD_DIR" -destination 'generic/platform=macOS' \
    ARCHS="$ARCHS_LIST" ONLY_ACTIVE_ARCH=NO "${SIGN_OVERRIDES[@]}" build >"$LOG" 2>&1; then
  grep -E 'error:' "$LOG" | sort -u >&2 || tail -30 "$LOG" >&2
  die "build failed (log: $LOG)"
fi

# Debug builds stay in build.noindex/ (no extra app icon); only Release is staged in dist/.
PRODUCT_NAME="$APP_NAME"
[ "$CONFIG" = "Debug" ] && PRODUCT_NAME="$APP_NAME Debug"
PRODUCT="$BUILD_DIR/Build/Products/$CONFIG/$PRODUCT_NAME.app"
if [ "$CONFIG" = "Release" ]; then
  APP="$DIST_DIR/$APP_NAME.app"
  rm -rf "$APP"
  ditto "$PRODUCT" "$APP"
else
  APP="$PRODUCT"
fi

# Re-sign the bundle (Release with the Hardened Runtime; no secure timestamp for local builds).
if [ "$NATIVE" = 0 ]; then
  if [ "$CONFIG" = "Release" ]; then
    codesign --force --options runtime --entitlements "$ROOT/MacSnip.entitlements" --sign "$IDENTITY" "$APP"
  elif [ "$IDENTITY" != "-" ]; then
    codesign --force --preserve-metadata=entitlements --sign "$IDENTITY" "$APP"
  fi
fi
codesign --verify --deep --strict "$APP"

BUILT="$(lipo -archs "$APP/Contents/MacOS/$PRODUCT_NAME")"
for arch in $ARCHS_LIST; do
  case " $BUILT " in *" $arch "*) ;; *) die "architecture $arch missing (built: $BUILT)" ;; esac
done
unregister_apps "$BUILD_DIR"
echo "Built $APP"
echo "Architectures: $BUILT"
info="$(signature_info "$APP")"
echo "Signature: $(grep -E -m1 '^(Authority|Signature)=' <<<"$info" || echo unknown)"
echo "This is a local build: not Developer ID signed, not notarized (see 'make sign')."
