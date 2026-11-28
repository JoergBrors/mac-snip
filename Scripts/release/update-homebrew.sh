#!/usr/bin/env bash
# Updates the cask in the tap from a published release: pushes to main with --direct, otherwise opens (or
# updates) a pull request. Never merges a pull request, never force-pushes, never downgrades.
#
# Usage: update-homebrew.sh [--tag vX.Y.Z] [--expected-sha256 HEX] [--direct] [--dry-run] [--install-test]
#        [--skip-validation]
# --install-test also installs and uninstalls the cask (disposable machines; may quit a running copy).
# Without --dry-run a token with write access to the tap is needed in HOMEBREW_TAP_TOKEN, or an authenticated
# `gh` login. The token is only used for push and pull request; it is never written to disk or printed.
# shellcheck source=Scripts/release/homebrew-lib.sh
source "$(dirname "$0")/homebrew-lib.sh"
load_homebrew_config
TAG_ARGS=(); DRY=0; VALIDATE=1; DIRECT=0; INSTALL=()
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) [ -z "$2" ] || TAG_ARGS+=(--tag "$2"); shift 2 ;;
    --expected-sha256) [ -z "$2" ] || TAG_ARGS+=(--expected-sha256 "$2"); shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --skip-validation) VALIDATE=0; shift ;;
    --direct) DIRECT=1; shift ;;
    --install-test) INSTALL=(--install); shift ;;
    *) die "unknown option $1" ;;
  esac
done
require git; require curl
check_repository "$HOMEBREW_TAP_REPOSITORY"; check_token "$HOMEBREW_CASK_NAME"; check_cask_path "$HOMEBREW_CASK_PATH"
REPORT="${HOMEBREW_REPORT:-$HB_ROOT/dist/HOMEBREW-REPORT.md}"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT

"$HB_ROOT/Scripts/release/verify-public-release.sh" ${TAG_ARGS[@]+"${TAG_ARGS[@]}"} --out "$WORK/release.env"
value() { sed -n "s/^$1=//p" "$WORK/release.env" | tr -d '"'; }
VERSION="$(value VERSION)"; SHA256="$(value SHA256)"; URL="$(value DOWNLOAD_URL)"; MIN="$(value MIN_MACOS)"

git clone -q "https://github.com/$HOMEBREW_TAP_REPOSITORY.git" "$WORK/tap"
cd "$WORK/tap"
BRANCH="release/$HOMEBREW_CASK_NAME-$VERSION"
current() {
  [ -f "$HOMEBREW_CASK_PATH" ] || return 0
  sed -nE 's/^ *version "([0-9.]+)"/\1/p' "$HOMEBREW_CASK_PATH" | head -1
}
ON_MAIN="$(current)"
if [ -n "$ON_MAIN" ] && version_older "$VERSION" "$ON_MAIN"; then
  die "refusing to downgrade $HOMEBREW_CASK_NAME from $ON_MAIN to $VERSION"
fi
# Continue an existing release branch, so that the push stays a fast-forward.
if [ "$DIRECT" = 1 ]; then
  BRANCH=main
elif git rev-parse -q --verify "refs/remotes/origin/$BRANCH" >/dev/null; then
  git checkout -q -b "$BRANCH" "origin/$BRANCH"
else
  git checkout -q -b "$BRANCH"
fi

"$HB_ROOT/Scripts/release/generate-homebrew-cask.sh" --metadata "$WORK/release.env" \
  --version "$VERSION" --sha256 "$SHA256" --url "$URL" --min-macos "$MIN" --output "$HOMEBREW_CASK_PATH"

# README: update the version cell of the rows marked for this cask (both languages).
if [ -f README.md ]; then
  python3 -I - "$HOMEBREW_CASK_NAME" "$VERSION" <<'PY'
import pathlib, re, sys
token, version = sys.argv[1:]
path = pathlib.Path("README.md")
text = path.read_text(encoding="utf-8")
pattern = re.compile(r"(<!-- version:%s -->)[0-9.]+(<!-- /version -->)" % re.escape(token))
text, count = pattern.subn(lambda m: m.group(1) + version + m.group(2), text)
print(f"README version fields updated: {count}" if count else f"README has no version field for {token}: add it manually")
path.write_text(text, encoding="utf-8")
PY
fi

report() { # report <result> [pull request]
  mkdir -p "$(dirname "$REPORT")"
  cat >"$REPORT" <<EOT
# Homebrew distribution report

| Item | Value |
| --- | --- |
| Date (UTC) | $(date -u +%Y-%m-%dT%H:%M:%SZ) |
| Cask | $HOMEBREW_TAP_REPOSITORY / $HOMEBREW_CASK_PATH |
| Version | $VERSION (on main before: ${ON_MAIN:-none}) |
| Download | $URL |
| SHA-256 (computed from the download) | \`$SHA256\` |
| Minimum macOS | $MIN |
| Local validation | $VALIDATION |
| Result | $1 |
| Pull request | ${2:-none} |
EOT
  echo "Report: $REPORT"
}

VALIDATION="skipped"
if [ "$VALIDATE" = 1 ] && command -v brew >/dev/null 2>&1; then
  "$HB_ROOT/Scripts/release/validate-homebrew.sh" ${INSTALL[@]+"${INSTALL[@]}"} "$WORK/tap"
  if [ ${#INSTALL[@]} -gt 0 ]; then VALIDATION="style, audit, download and installation passed"
  else VALIDATION="style, audit and download passed (installation is tested by the tap workflow)"; fi
fi

git add -- "$HOMEBREW_CASK_PATH"
[ -f README.md ] && git add -- README.md
if git diff --cached --quiet && [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/HEAD 2>/dev/null || git rev-parse origin/main)" ]; then
  echo "The tap already provides $HOMEBREW_CASK_NAME $VERSION; nothing to do."
  report "no change"
  exit 0
fi
git config user.name "${GIT_AUTHOR_NAME:-github-actions[bot]}"
git config user.email "${GIT_AUTHOR_EMAIL:-41898282+github-actions[bot]@users.noreply.github.com}"
git diff --cached --quiet || git commit -q -m "$HOMEBREW_CASK_NAME $VERSION"

if [ "$DRY" = 1 ]; then
  echo "--- dry run: changes against main (nothing pushed) ---"
  git --no-pager diff origin/main -- . || true
  report "dry run, nothing pushed"
  exit 0
fi

require gh
if [ "$DIRECT" = 1 ]; then
  if [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ]; then
    echo "The tap already provides $HOMEBREW_CASK_NAME $VERSION; nothing to push."
    report "no change"; exit 0
  fi
fi
if [ -n "${HOMEBREW_TAP_TOKEN:-}" ]; then export GH_TOKEN="$HOMEBREW_TAP_TOKEN"; fi
# Credentials are passed to git through gh for this command only.
git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push -q origin "HEAD:refs/heads/$BRANCH" \
  || die "push failed: check the token's access to $HOMEBREW_TAP_REPOSITORY (Contents: read and write); \
if main moved meanwhile, run the Homebrew sync again"
if [ "$DIRECT" = 1 ]; then
  echo "Pushed $HOMEBREW_CASK_NAME $VERSION to $HOMEBREW_TAP_REPOSITORY main."
  report "pushed to main ($(git rev-parse --short HEAD))"
  exit 0
fi
PR="$(gh pr list -R "$HOMEBREW_TAP_REPOSITORY" --head "$BRANCH" --state open --json url -q '.[0].url')"
if [ -z "$PR" ]; then
  PR="$(gh pr create -R "$HOMEBREW_TAP_REPOSITORY" --base main --head "$BRANCH" \
        --title "$HOMEBREW_CASK_NAME $VERSION" \
        --body "Update of \`$HOMEBREW_CASK_NAME\` to $VERSION from $URL

SHA-256 computed from the published file: \`$SHA256\`

Merge manually after the *Validate* workflow passed.")" \
    || die "pull request could not be created (token needs Pull requests: read and write)"
fi
echo "Pull request: $PR"
report "pull request open (not merged)" "$PR"
