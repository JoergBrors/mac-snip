#!/usr/bin/env bash
# Runs the automated checklist. Usage: check.sh [--live] [--update-doc]
#   --live        additionally run real screen capture checks as "MacSnip Debug" (needs an Apple Development
#                 certificate and its Screen Recording permission; shows windows briefly - do not touch the Mac)
#   --update-doc  write the results into docs/TESTING.md (otherwise only build.noindex/CHECKLIST-REPORT.md)
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/release/lib.sh"
LIVE=0; DOC_ARGS=()
for arg in "$@"; do
  case "$arg" in
    --live) LIVE=1 ;;
    --update-doc) DOC_ARGS=(--update-doc) ;;
    *) die "unknown option $arg" ;;
  esac
done
status=0
if [ "$LIVE" = 0 ]; then
  "$ROOT/Scripts/test.sh" unit || status=$?
  LOG="$BUILD_DIR/test-$APP_NAME.log"
else
  identity_fingerprint "Apple Development" "$APPLE_DEVELOPMENT_TEAM_ID" "$APPLE_DEVELOPMENT_IDENTITY" >/dev/null \
    || die "live checks need an Apple Development certificate (a stable identity for the permission)"
  "$ROOT/Scripts/generate-project.sh" >/dev/null
  mkdir -p "$BUILD_DIR/live"
  TARGET="$BUILD_DIR/live/check-target"
  swiftc -swift-version 5 -o "$TARGET" "$ROOT/Tests/CheckTarget/main.swift"
  pkill -x "$APP_NAME" 2>/dev/null || true # a running copy would only add windows and a hotkey
  LOG="$BUILD_DIR/live/test.log"
  rm -rf "${BUILD_DIR:?}/screenshots"
  export TEST_RUNNER_MACSNIP_SCREENSHOTS="$BUILD_DIR/screenshots"
  TEST_RUNNER_MACSNIP_LIVE=1 TEST_RUNNER_MACSNIP_CHECK_TARGET="$TARGET" \
    xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -derivedDataPath "$BUILD_DIR/live" \
    -destination "platform=macOS,arch=$(uname -m)" -parallel-testing-enabled NO \
    DEVELOPMENT_TEAM="$APPLE_DEVELOPMENT_TEAM_ID" CODE_SIGN_IDENTITY="Apple Development" \
    ENABLE_HARDENED_RUNTIME=NO test >"$LOG" 2>&1 || status=$?
  unregister_apps "$BUILD_DIR/live"
  grep -E "error:|Executed [0-9]+ tests|\*\* TEST" "$LOG" | tail -20 || true
fi
python3 -I "$ROOT/Scripts/checklist.py" "$LOG" "$BUILD_DIR/CHECKLIST-REPORT.md" ${DOC_ARGS[@]+"${DOC_ARGS[@]}"} || status=1
echo "Report: $BUILD_DIR/CHECKLIST-REPORT.md"
exit "$status"
