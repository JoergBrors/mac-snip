#!/usr/bin/env bash
# Local entry point used by the Makefile: homebrew.sh init|check|generate|install-test|update
# shellcheck source=Scripts/release/homebrew-lib.sh
source "$(dirname "$0")/homebrew-lib.sh"
load_homebrew_config
check_repository "$HOMEBREW_TAP_REPOSITORY"; check_cask_path "$HOMEBREW_CASK_PATH"
DIR="$HB_ROOT/$HOMEBREW_TAP_DIRECTORY"
here="$HB_ROOT/Scripts/release"
case "${1:-}" in
  init)
    if [ ! -e "$DIR" ]; then
      git clone "https://github.com/$HOMEBREW_TAP_REPOSITORY.git" "$DIR"
    else
      origin="$(git -C "$DIR" remote get-url origin 2>/dev/null || true)"
      case "${origin%.git}" in
        "https://github.com/$HOMEBREW_TAP_REPOSITORY"|"git@github.com:$HOMEBREW_TAP_REPOSITORY") ;;
        *) die "$DIR exists but its origin is '$origin'" ;;
      esac
      echo "Using existing checkout $DIR (not modified)"
    fi ;;
  check)
    require gh
    "$here/verify-public-release.sh"
    if [ -f "$DIR/$HOMEBREW_CASK_PATH" ]; then grep -E '^ *(version|sha256) ' "$DIR/$HOMEBREW_CASK_PATH"; fi
    echo "Variables:"; gh variable list -R "$APP_REPOSITORY"
    echo "Repository secrets (names):"; gh secret list -R "$APP_REPOSITORY" | awk '{print "  " $1}'
    echo "release-signing secrets (names):"; gh secret list -R "$APP_REPOSITORY" --env release-signing | awk '{print "  " $1}'
    echo "The access of HOMEBREW_TAP_TOKEN can only be tested by running the Homebrew sync workflow." ;;
  generate)
    meta="$(mktemp)"; trap 'rm -f "$meta"' EXIT
    "$here/verify-public-release.sh" --out "$meta"
    [ -d "$DIR" ] || die "no tap checkout (make homebrew-init)"
    "$here/generate-homebrew-cask.sh" --metadata "$meta" --output "$DIR/$HOMEBREW_CASK_PATH" ;;
  install-test)
    [ "${CONFIRM:-}" = yes ] || die "this installs into a temporary directory and may quit a running $APP_NAME: use CONFIRM=yes"
    "$here/validate-homebrew.sh" --install "$DIR" ;;
  update)
    [ "${CONFIRM:-}" = yes ] || die "this pushes the cask to $HOMEBREW_TAP_REPOSITORY main: use CONFIRM=yes"
    "$here/update-homebrew.sh" --direct ;;
  *) die "usage: homebrew.sh init|check|generate|install-test|update" ;;
esac
