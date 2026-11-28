#!/usr/bin/env bash
# Offline tests of the Homebrew helpers (no network, no Homebrew needed).
# shellcheck source=Scripts/release/homebrew-lib.sh
source "$(dirname "$0")/homebrew-lib.sh"
GEN="$HB_ROOT/Scripts/release/generate-homebrew-cask.sh"
SHA="$(printf 'a%.0s' {1..64})"
passed=0
ok() { passed=$((passed + 1)); }
gen() {
  "$GEN" --version 2.0.1 --sha256 "$SHA" --min-macos 14.0 --arch arm64 --token demo --app-name Demo \
    --bundle-id app.demo --description "Demo tool" --homepage https://example.com/demo --repository me/demo \
    --url https://github.com/me/demo/releases/download/v2.0.1/Demo-2.0.1-arm64.dmg --dry-run "$@"
}
out="$(gen)"
grep -qF 'url "https://github.com/me/demo/releases/download/v#{version}/Demo-#{version}-arm64.dmg"' <<<"$out" || die "url template"; ok
grep -qF 'depends_on macos: :sonoma' <<<"$out" || die "macOS"; ok
grep -qF 'depends_on arch: :arm64' <<<"$out" || die "arch"; ok
grep -q 'no_check\|zap' <<<"$out" && die "forbidden stanza"; ok
[[ "$(gen --arch universal)" != *"depends_on arch"* ]] || die "universal must not restrict the CPU"; ok
reject() { if gen "$@" >/dev/null 2>&1; then die "accepted: $*"; fi; ok; }
reject --sha256 abc
reject --version '1.0;rm'
reject --description 'x" ; system("id") #'
# shellcheck disable=SC2016 # the literal text is the test input
reject --homepage 'https://e.com/$(id)'
reject --url https://evil.example/Demo-2.0.1-arm64.dmg
reject --token '../x'
reject --min-macos 99
version_older 1.9.0 1.10.0 || die "version order"; ok
if version_older 1.2.0 1.2.0 || version_older 2.0.0 1.9.9; then die "version order"; fi; ok
echo "Homebrew script tests passed ($passed checks)."
