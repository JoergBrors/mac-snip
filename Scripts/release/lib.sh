# shellcheck shell=bash disable=SC2034
# Shared helpers of the release scripts (sourced, not executed).
# shellcheck source=Scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

BUNDLE_ID="app.macsnip.MacSnip"
APP="$DIST_DIR/$APP_NAME.app"
NOTARY_DIR="$DIST_DIR/notarization"

# Architecture label of the binaries actually contained in an app bundle.
arch_label() {
  case "$(lipo -archs "$1/Contents/MacOS/$APP_NAME")" in
    arm64) echo arm64 ;;
    "x86_64 arm64"|"arm64 x86_64") echo universal ;;
    *) die "unsupported architectures in $1" ;;
  esac
}
default_dmg() {
  local label="$APP_ARCHITECTURE" suffix=""
  [ -d "$APP" ] && label="$(arch_label "$APP")"
  [ "${ALLOW_UNSIGNED:-0}" = 1 ] && suffix="-unsigned"
  echo "$DIST_DIR/$APP_NAME-$VERSION-$label$suffix.dmg"
}

# identity_fingerprint <kind> <team> <preferred name>
# Prints the SHA-1 of a *valid* identity. Fingerprints avoid trouble with non-ASCII certificate names.
identity_fingerprint() {
  local kind="$1" team="$2" name="$3" policy=(-p codesigning) list hits fp
  [ "$kind" = "Developer ID Installer" ] && policy=()
  list="$(security find-identity -v ${policy[@]+"${policy[@]}"} 2>/dev/null)"
  hits=""
  if [ -n "$name" ]; then
    hits="$(printf '%s\n' "$list" | LC_ALL=C grep -F "\"$name\"" | awk '{print $2}' | sort -u || true)"
  fi
  if [ -z "$hits" ] && [ -n "$team" ]; then
    for fp in $(printf '%s\n' "$list" | LC_ALL=C grep -F "\"$kind: " | awk '{print $2}' | sort -u || true); do
      [ "$(cert_team "$fp")" = "$team" ] && hits="$hits$fp"$'\n'
    done
    hits="$(printf '%s' "$hits")"
  fi
  [ -n "$hits" ] || return 1
  [ "$(printf '%s\n' "$hits" | wc -l | tr -d ' ')" = 1 ] || {
    echo "error: several '$kind' identities for team $team; set the identity name in config/signing.env" >&2
    return 2
  }
  echo "$hits"
}

# PEM of the certificate with the given SHA-1 fingerprint. Reads all input to keep pipefail happy.
cert_pem() {
  security find-certificate -a -Z -p | awk -v want="$1" '
    /^SHA-1 hash:/ { keep = ($3 == want && !done) }
    keep && /BEGIN CERTIFICATE/ { out = 1 }
    out { print }
    out && /END CERTIFICATE/ { out = 0; done = 1 }'
}
# RFC 2253 output is the same in LibreSSL and OpenSSL 3/4; their default formats differ.
team_from_subject() { sed -nE 's/.*(^subject= *|,)OU=([A-Z0-9]{10})(,.*|$)/\2/p'; }
cert_team() { cert_pem "$1" | openssl x509 -noout -subject -nameopt RFC2253 2>/dev/null | team_from_subject; }

# Validates team and certificate chain. verify_identity <fingerprint> <team> [verify-cert policy]
verify_identity() {
  local tmp team result=0
  team="$(cert_team "$1")"
  [ "$team" = "$2" ] || { echo "team of certificate is '$team', expected '$2'" >&2; return 1; }
  tmp="$(mktemp)"
  cert_pem "$1" >"$tmp"
  security verify-cert -c "$tmp" -p "${3:-codeSign}" >/dev/null 2>&1 || result=1
  rm -f "${tmp:?}"
  if [ "$result" != 0 ]; then
    echo "certificate chain is not valid. If the intermediate is missing, install Apple's Developer ID G2 CA:" >&2
    echo "  curl -fsSLO https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer" >&2
    echo "  security import DeveloperIDG2CA.cer -k ~/Library/Keychains/login.keychain-db" >&2
  fi
  return "$result"
}

require_distribution_identity() {
  FINGERPRINT="$(identity_fingerprint "Developer ID Application" "$APPLE_DISTRIBUTION_TEAM_ID" "$APPLE_DISTRIBUTION_IDENTITY")" \
    || die "no valid 'Developer ID Application' identity for team $APPLE_DISTRIBUTION_TEAM_ID (run: make signing-check)"
  verify_identity "$FINGERPRINT" "$APPLE_DISTRIBUTION_TEAM_ID" || die "distribution identity failed validation"
}

# codesign details; captured first so that `grep -q` cannot break the pipe under pipefail.
signature_info() { codesign --display --verbose=4 "$1" 2>&1; }
has_line() { grep -E -q -- "$2" <<<"$1"; }

# Credentials for notarytool: Keychain profile, or an App Store Connect API key (CI).
notary_auth() {
  if [ -n "${NOTARY_KEY:-}" ] && [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER_ID:-}" ]; then
    AUTH=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
  else
    AUTH=(--keychain-profile "$APPLE_NOTARY_PROFILE")
  fi
}
notary_check() { notary_auth; xcrun notarytool history "${AUTH[@]}" >/dev/null 2>&1; }
notary_help() {
  cat >&2 <<EOT
Notarization credentials are not available. Create the Keychain profile yourself (interactive; it asks for an
app-specific password from https://account.apple.com, which is stored only in your Keychain):

  xcrun notarytool store-credentials "$APPLE_NOTARY_PROFILE" \\
    --apple-id "YOUR_APPLE_ID" \\
    --team-id "$APPLE_DISTRIBUTION_TEAM_ID"
EOT
}
