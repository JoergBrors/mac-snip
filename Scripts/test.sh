#!/usr/bin/env bash
# Usage: test.sh [unit|ui]   (ui needs a logged-in session and automation permission)
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"
"$ROOT/Scripts/generate-project.sh"
SCHEME="$APP_NAME"
[ "${1:-unit}" = "ui" ] && SCHEME="${APP_NAME}UITests"
mkdir -p "$BUILD_DIR"
RESULT="$BUILD_DIR/TestResults-$SCHEME.xcresult"
LOG="$BUILD_DIR/test-$SCHEME.log"
rm -rf "$RESULT"
export TEST_RUNNER_MACSNIP_SCREENSHOTS="$BUILD_DIR/screenshots"
if [ -n "${CI:-}" ]; then export TEST_RUNNER_MACSNIP_CI=1; fi
rm -rf "${BUILD_DIR:?}/screenshots"
status=0
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$SCHEME" -derivedDataPath "$BUILD_DIR" \
  -destination "platform=macOS,arch=$(uname -m)" -resultBundlePath "$RESULT" \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= test >"$LOG" 2>&1 || status=$?
grep -E "error:|Executed [0-9]+ tests|\*\* TEST" "$LOG" | tail -40 || true
unregister_apps "$BUILD_DIR"
echo "Log: $LOG"
exit "$status"
