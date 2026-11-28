#!/usr/bin/env bash
# Validates the local development and release environment.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
"$ROOT/Scripts/bootstrap.sh"
echo "Release tooling"
for tool in codesign security spctl hdiutil lipo shasum productbuild productsign iconutil; do require "$tool" ""; echo "  ok       $tool"; done
for tool in notarytool stapler; do xcrun --find "$tool" >/dev/null || die "$tool missing"; echo "  ok       $tool"; done
for tool in create-dmg syspolicy_check gh; do
  if command -v "$tool" >/dev/null; then echo "  ok       $tool (optional)"; else echo "  optional $tool not found"; fi
done
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then echo "  ok       GitHub CLI authenticated"
else echo "  optional GitHub CLI not authenticated (needed for publish only)"; fi
