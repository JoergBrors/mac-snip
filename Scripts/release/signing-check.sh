#!/usr/bin/env bash
# Validates certificates, identities, private key access and signing configuration. Changes nothing.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
fail=0
report() { printf '  %-8s %s\n' "$1" "$2"; }

check() { # check <label> <kind> <team> <name> <mandatory>
  local fp chain=codeSign
  [ "$2" = "Developer ID Installer" ] && chain=basic
  if ! fp="$(identity_fingerprint "$2" "$3" "$4")"; then
    if [ "$5" = 1 ]; then report MISSING "$1: no valid '$2' identity for team $3"; fail=1
    else report optional "$1: no valid '$2' identity for team $3"; fi
    return 0
  fi
  if ! verify_identity "$fp" "$3" "$chain"; then report INVALID "$1"; fail=1; return 0; fi
  report ok "$1: team $3, chain valid, $(cert_pem "$fp" | openssl x509 -noout -enddate | sed 's/notAfter=/expires /'), SHA-1 $fp"
  cert_pem "$fp" | openssl x509 -noout -checkend 2592000 >/dev/null || report WARNING "$1 expires within 30 days"
  if [ "$chain" = codeSign ]; then
    # Real private key access: sign a scratch binary (macOS may ask to allow access once).
    local tmp; tmp="$(mktemp -d)"
    cp /usr/bin/true "$tmp/probe"
    if codesign --force --sign "$fp" "$tmp/probe" 2>/dev/null; then report ok "$1: private key usable"
    else report FAILED "$1: private key not usable by codesign"; fail=1; fi
    rm -f "${tmp:?}/probe"; rmdir "${tmp:?}"
  fi
}

echo "Signing configuration"
check "development" "Apple Development" "$APPLE_DEVELOPMENT_TEAM_ID" "$APPLE_DEVELOPMENT_IDENTITY" 0
check "distribution" "Developer ID Application" "$APPLE_DISTRIBUTION_TEAM_ID" "$APPLE_DISTRIBUTION_IDENTITY" 1
check "installer" "Developer ID Installer" "$APPLE_DISTRIBUTION_TEAM_ID" "${APPLE_INSTALLER_IDENTITY:-}" 0
# Allowed: the camera resource entitlement (needed with the Hardened Runtime). Everything else is rejected.
unexpected="$(grep -Eo '<key>[^<]+</key>' "$ROOT/MacSnip.entitlements" | grep -v '<key>com.apple.security.device.camera</key>' || true)"
if [ -n "$unexpected" ]; then
  report FAILED "unexpected entitlements: $unexpected"; fail=1
else report ok "entitlements: camera only; no get-task-allow, no Hardened Runtime exceptions"; fi
if notary_check; then report ok "notarization credentials accepted"
else report MISSING "notarization profile '$APPLE_NOTARY_PROFILE' (needed for notarize and release)"; notary_help; fi
[ "$fail" = 0 ] || die "signing check failed"
echo "Mandatory signing checks passed."
