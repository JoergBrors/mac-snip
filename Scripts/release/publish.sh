#!/usr/bin/env bash
# Creates a DRAFT GitHub release from a verified local release. Never creates or pushes tags.
# Approval: type the tag when asked, or set CONFIRM=<tag>.
# shellcheck source=Scripts/release/lib.sh
source "$(dirname "$0")/lib.sh"
require gh "Install with: brew install gh"
TAG="v$VERSION"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "MARKETING_VERSION '$VERSION' is not a semantic version"
[ -z "$(git status --porcelain)" ] || die "uncommitted changes: the release must correspond to a commit"
[ "$(git rev-parse -q --verify "refs/tags/$TAG^{commit}" || true)" = "$(git rev-parse HEAD)" ] \
  || die "tag $TAG must exist and point to HEAD (git tag -a $TAG -m \"MacSnip $VERSION\")"
git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null \
  || die "tag $TAG is not on origin. Push it yourself when approved: git push origin $TAG"
# Verify again now, so that the report describes exactly the files being uploaded.
"$ROOT/Scripts/release/verify.sh" || die "release verification failed"
files=("$DIST_DIR/SHA256SUMS.txt" "$DIST_DIR/RELEASE-REPORT.md")
while read -r _ name; do files+=("$DIST_DIR/$name"); done <"$DIST_DIR/SHA256SUMS.txt"
echo "About to upload to a draft release $TAG:"; printf '  %s\n' "${files[@]}"
if [ "${CONFIRM:-}" != "$TAG" ]; then
  [ -t 0 ] || die "approval required: CONFIRM=$TAG make publish"
  read -r -p "Type $TAG to continue: " answer
  [ "$answer" = "$TAG" ] || die "not approved"
fi
if gh release view "$TAG" >/dev/null 2>&1; then
  [ "$(gh release view "$TAG" --json isDraft -q .isDraft)" = true ] || die "release $TAG is already published"
  gh release upload "$TAG" "${files[@]}" --clobber
else
  gh release create "$TAG" "${files[@]}" --draft --verify-tag --title "MacSnip $TAG" --generate-notes
fi
echo "Draft ready. Review and publish it on GitHub (or: gh release edit $TAG --draft=false)."
