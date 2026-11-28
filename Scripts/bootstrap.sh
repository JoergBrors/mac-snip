#!/usr/bin/env bash
# Checks the development environment. Installs nothing.
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"

[ "$(uname -s)" = "Darwin" ] || die "native builds require macOS"
fail=0
ok()   { echo "  ok       $*"; }
miss() { echo "  MISSING  $*"; fail=1; }

echo "MacSnip environment check"
ok "macOS $(sw_vers -productVersion) ($(uname -m))"
if dev="$(xcode-select -p 2>/dev/null)"; then ok "developer directory: $dev"; else miss "developer directory (xcode-select)"; fi
if x="$(xcodebuild -version 2>/dev/null)"; then ok "$(echo "$x" | tr '\n' ' ')"
else miss "full Xcode (run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer)"; fi
if s="$(swift --version 2>/dev/null | head -1)"; then ok "$s"; else miss "swift"; fi
if sdk="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null)"; then ok "macOS SDK $sdk"; else miss "macOS SDK"; fi
if command -v xcodegen >/dev/null; then ok "XcodeGen $(xcodegen --version | awk '{print $2}')"; else miss "xcodegen (brew install xcodegen)"; fi
for tool in git make codesign hdiutil lipo ditto shasum plutil; do
  if command -v "$tool" >/dev/null; then ok "$tool"; else miss "$tool"; fi
done
for tool in shellcheck docker; do
  if command -v "$tool" >/dev/null; then ok "$tool (optional)"; else echo "  optional $tool not found"; fi
done
[ "$fail" = 0 ] || die "environment incomplete"
echo "Environment ready."
