# shellcheck shell=bash disable=SC2034
# Shared helpers of the Homebrew scripts (sourced). Independent of the rest of the project.
set -euo pipefail
HB_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

die() { echo "error: $*" >&2; exit 1; }
require() { command -v "$1" >/dev/null 2>&1 || die "$1 not found"; }

# Environment > file. Only KEY=VALUE lines are read; nothing is executed.
load_homebrew_config() {
  local file="${HOMEBREW_CONFIG:-$HB_ROOT/config/homebrew.env}" line key value
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    [[ "$line" =~ ^([A-Z][A-Z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"; value="${BASH_REMATCH[2]}"
    if [[ "$value" =~ ^\"(.*)\"$ ]]; then value="${BASH_REMATCH[1]}"; fi
    [ -n "${!key:-}" ] || export "$key=$value"
  done <"$file"
}

# Validators: every value that reaches a shell command or the cask is checked first.
check() { # check <name> <value> <extended regex>
  [[ "$2" =~ $3 ]] || die "invalid $1: '$2'"
}
check_version()    { check version "$1" '^[0-9]+\.[0-9]+\.[0-9]+$'; }
check_repository() { check repository "$1" '^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9._-]+$'; }
check_token()      { check "cask token" "$1" '^[a-z0-9][a-z0-9-]*$'; }
check_app_name()   { check "application name" "$1" '^[A-Za-z0-9][A-Za-z0-9 ._-]*$'; }
check_bundle_id()  { check "bundle identifier" "$1" '^[A-Za-z0-9.-]+$'; }
check_sha256()     { check sha256 "$1" '^[0-9a-f]{64}$'; }
check_url()        { check URL "$1" '^https://[A-Za-z0-9./_~%+-]+$'; }
check_arch()       { check architecture "$1" '^(arm64|x86_64|universal)$'; }
check_cask_path()  { check "cask path" "$1" '^Casks/([a-z0-9]/)?[a-z0-9][a-z0-9-]*\.rb$'; }
check_text()       { check description "$1" '^[A-Za-z0-9 ,.()+-]{1,80}$'; }

# Homebrew symbol for a minimum macOS version; empty when no explicit requirement is needed.
macos_symbol() {
  case "${1%%.*}" in
    10|11) echo "" ;;
    12) echo monterey ;; 13) echo ventura ;; 14) echo sonoma ;; 15) echo sequoia ;;
    26) echo tahoe ;; 27) echo golden_gate ;;
    *) die "unknown macOS version '$1': extend macos_symbol" ;;
  esac
}

# True when version $1 is older than version $2.
version_older() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$1" ]
}
