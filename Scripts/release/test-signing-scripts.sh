#!/usr/bin/env bash
# Offline test of the certificate parsing, with every openssl found on this machine (no keychain needed).
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT
tested=0
for ssl in /usr/bin/openssl /opt/homebrew/bin/openssl "$(command -v openssl)"; do
  [ -x "$ssl" ] || continue
  # A throwaway self-signed certificate with a subject shaped like Apple's.
  "$ssl" req -x509 -newkey rsa:2048 -nodes -days 1 -keyout "$WORK/key" -out "$WORK/cert" \
    -subj "/UID=ABCDE12345/CN=Developer ID Application: Test (ABCDE12345)/OU=ABCDE12345/O=Test, Inc/C=DE" \
    >/dev/null 2>&1 || die "could not create a test certificate with $ssl"
  team="$("$ssl" x509 -in "$WORK/cert" -noout -subject -nameopt RFC2253 | team_from_subject)"
  [ "$team" = ABCDE12345 ] || die "team '$team' read with $("$ssl" version)"
  tested=$((tested + 1))
  echo "team ID parsed with $("$ssl" version)"
done
[ "$tested" -gt 0 ] || die "no openssl found"
