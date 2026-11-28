#!/usr/bin/env bash
# Usage: build.sh [Debug|Release]
# Environment:
#   UNIVERSAL=1                 build arm64 + x86_64
#   CODESIGN_IDENTITY="..."     e.g. "Developer ID Application: Name (TEAMID)" or an Apple Development identity
# Release is written to dist/MacSnip.app, Debug stays in build.noindex/Build/Products/Debug/.
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"

CONFIG="${1:-Debug}"
case "$CONFIG" in Debug|Release) ;; *) die "configuration must be Debug or Release" ;; esac
"$ROOT/Scripts/generate-project.sh"

if [ "$UNIVERSAL" = "1" ]; then ARCHS_LIST="arm64 x86_64"; else ARCHS_LIST="arm64"; fi
# Without an explicit identity, prefer a local certificate: macOS binds the Screen Recording permission to
# the signature, and an ad-hoc signature changes with every build. CODESIGN_IDENTITY=- forces ad-hoc.
IDENTITY="${CODESIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  # Select by SHA-1 fingerprint: names with non-ASCII characters can get mangled on the way to codesign.
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | LC_ALL=C sed -nE 's/^ *[0-9]+\) ([0-9A-F]{40}) "(Apple Development: [^"]*|MacSnip Local)".*/\1/p' | head -1)"
  IDENTITY="${IDENTITY:--}"
fi

mkdir -p "$BUILD_DIR" "$DIST_DIR"
LOG="$BUILD_DIR/build-$CONFIG.log"
echo "Building $APP_NAME $VERSION ($CONFIG, $ARCHS_LIST)..."
if ! xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration "$CONFIG" \
    -derivedDataPath "$BUILD_DIR" -destination 'generic/platform=macOS' \
    ARCHS="$ARCHS_LIST" ONLY_ACTIVE_ARCH=NO build >"$LOG" 2>&1; then
  grep -E 'error:' "$LOG" | sort -u >&2 || tail -30 "$LOG" >&2
  die "build failed (log: $LOG)"
fi

# Debug builds stay in build.noindex/ (no extra app icon); only Release is staged in dist/.
PRODUCT="$BUILD_DIR/Build/Products/$CONFIG/$APP_NAME.app"
if [ "$CONFIG" = "Release" ]; then
  APP="$DIST_DIR/$APP_NAME.app"
  rm -rf "$APP"
  ditto "$PRODUCT" "$APP"
else
  APP="$PRODUCT"
fi

# Re-sign the final bundle. Release uses the Hardened Runtime; Developer ID additionally a secure timestamp.
SIGN_ARGS=(--force --sign "$IDENTITY")
# The identity may be a fingerprint, so look up its name to recognize Developer ID certificates.
IDENTITY_NAME="$IDENTITY"
if [ "$IDENTITY" != "-" ]; then
  IDENTITY_NAME="$(security find-identity -p codesigning 2>/dev/null | LC_ALL=C grep -F "$IDENTITY" | head -1 || true)"
fi
if [ "$CONFIG" = "Release" ]; then
  SIGN_ARGS+=(--options runtime --entitlements "$ROOT/MacSnip.entitlements")
  case "$IDENTITY_NAME" in *"Developer ID"*) SIGN_ARGS+=(--timestamp) ;; esac
  codesign "${SIGN_ARGS[@]}" "$APP"
elif [ "$IDENTITY" != "-" ]; then
  codesign "${SIGN_ARGS[@]}" --preserve-metadata=entitlements "$APP"
fi
codesign --verify --deep --strict "$APP"

BUILT="$(lipo -archs "$APP/Contents/MacOS/$APP_NAME")"
for arch in $ARCHS_LIST; do
  case " $BUILT " in *" $arch "*) ;; *) die "architecture $arch missing (built: $BUILT)" ;; esac
done
unregister_apps "$BUILD_DIR"
echo "Built $APP"
echo "Architectures: $BUILT"
if [ "$IDENTITY" = "-" ]; then
  echo "Signing: ad-hoc (local development build). NOT Developer ID signed, NOT notarized."
else
  echo "Signing: $IDENTITY. NOT notarized (run Scripts/notarize.sh)."
fi
