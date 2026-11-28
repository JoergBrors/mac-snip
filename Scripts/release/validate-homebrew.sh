#!/usr/bin/env bash
# Validates the cask in a local tap checkout using the tap's own validation script.
#
# Usage: validate-homebrew.sh [--install] [tap-directory]
# The checkout is tapped temporarily under a private name, trusted, and removed again afterwards.
# --install installs into a temporary directory and uninstalls (may quit a running copy of the app).
# shellcheck source=Scripts/release/homebrew-lib.sh
source "$(dirname "$0")/homebrew-lib.sh"
load_homebrew_config
INSTALL=""
if [ "${1:-}" = "--install" ]; then INSTALL="--install"; shift; fi
DIR="${1:-$HB_ROOT/$HOMEBREW_TAP_DIRECTORY}"
check_cask_path "$HOMEBREW_CASK_PATH"
require brew; require ruby
[ -f "$DIR/$HOMEBREW_CASK_PATH" ] || die "$DIR/$HOMEBREW_CASK_PATH not found"
[ -x "$DIR/Scripts/validate-cask.sh" ] || die "the tap has no Scripts/validate-cask.sh"
ruby -c "$DIR/$HOMEBREW_CASK_PATH" >/dev/null

TAP="local-validation/check-$$"
TAPDIR="$(brew --repository)/Library/Taps/local-validation/homebrew-check-$$"
DEVELOPER="$(brew developer 2>/dev/null || true)"
cleanup() {
  brew untrust --tap "$TAP" >/dev/null 2>&1 || true
  rm -rf "${TAPDIR:?}"
  rmdir "$(dirname "$TAPDIR")" 2>/dev/null || true
  # `brew audit` switches developer mode on; restore the previous state.
  case "$DEVELOPER" in *disabled*) brew developer off >/dev/null 2>&1 || true ;; esac
}
trap cleanup EXIT
mkdir -p "$(dirname "$TAPDIR")"
cp -R "$DIR" "$TAPDIR"
if brew commands --quiet | grep -qx trust; then brew trust --tap "$TAP" >/dev/null; fi
bash "$TAPDIR/Scripts/validate-cask.sh" $INSTALL "$TAP" "$TAPDIR/$HOMEBREW_CASK_PATH"
