# Releases

Setup: [SIGNING.md](SIGNING.md) and [NOTARIZATION.md](NOTARIZATION.md). Signing runs on macOS, never in Docker.

## Local production release

1. Set `MARKETING_VERSION` (semantic version) and raise `CURRENT_PROJECT_VERSION` in `project.yml`; update
   `CHANGELOG.md`; commit.
2. `make release` runs doctor, signing check, tests, build, sign, app notarization, DMG, DMG
   notarization, optional PKG and verification. It stops at the first failure and publishes nothing.
3. Review `dist/RELEASE-REPORT.md` and test the DMG on a Mac.
4. Publish by pushing the version tag (*GitHub Actions* below). `make publish` is only for uploading a local build
   to the draft of an already existing tag whose pipeline did not publish.

Universal build: `APP_ARCHITECTURE=universal make release` (publish with the same variable).

Single steps (`make dmg` must follow the app notarization):

```bash
make build-release sign
make notarize ARTIFACT=dist/MacSnip.app
make dmg notarize verify-release
```

## Release notes

Write `docs/releases/v<version>.md` (German and English) and commit it before tagging; the pipeline uses it.

## Output

`dist/`: `MacSnip.app`, `MacSnip-<version>-<arch>.dmg` (and `.sha256`), optional `.pkg`, `SHA256SUMS.txt`,
`RELEASE-REPORT.md`, `notarization/`.

`make verify-release` checks the DMG and the app inside it and exits non-zero unless everything passes,
including notarization, stapling, Gatekeeper and `syspolicy_check`.

## GitHub Actions

One pipeline, `release.yml` ([architecture](RELEASE-ARCHITECTURE.md), [signing setup](GITHUB-SIGNING.md)):

| Trigger | Result |
| --- | --- |
| commit, pull request (`build.yml`) | checks, tests, analysis |
| **push of tag `vX.Y.Z`** | build, sign and notarize (one approval), **publish, update the Homebrew tap** |
| dispatch `dry-run` | build and test (optionally of a tag) |
| dispatch `draft` | signed and notarized files in a draft release for review |
| dispatch `publish` | publishes that draft and updates the tap |

### Release by tag

```bash
# 1. bump MARKETING_VERSION and CURRENT_PROJECT_VERSION in project.yml, write docs/releases/vX.Y.Z.md
#    and the changelog, commit and push to main
# 2. wait for CI, then:
git tag -a vX.Y.Z -m "MacSnip X.Y.Z" && git push origin vX.Y.Z
# 3. approve the "release-signing" deployment on the run page (GitHub sends a notification)
```

Everything else is automatic. **A pushed tag publishes a public release.** The tag must equal the version in
`project.yml` and be part of `main`. Without release notes file, notes are generated.

A tag publishes without review. To look at the files first, use `make release` (local, publishes nothing). The
manual `draft` and `publish` dispatches need an existing tag and are meant for repeating a failed release.

Do not combine a tag with `make publish`: the pipeline creates the release itself.

## Installation for users

With Homebrew ([HOMEBREW.md](HOMEBREW.md)), or open the DMG, drag MacSnip onto *Applications*, eject, start it and
grant Screen Recording.

## Troubleshooting

| Symptom | Remedy |
| --- | --- |
| tag differs from version | delete the tag, fix `project.yml`, tag again |
| `create-dmg` layout missing | allow the terminal to control Finder; see `build.noindex/create-dmg.log`. A plain DMG is the fallback |
| `NOT RELEASABLE` | see the failed rows and `dist/notarization/verification.log` |
| release already published | publish a new version instead |
| pipeline failed, cause outside the repository | fix it, then *Re-run failed jobs* |
| pipeline failed, fix needs a commit | a re-run uses the old commit: move the tag only if no release exists, otherwise release a new version |
| Homebrew update failed | [HOMEBREW.md](HOMEBREW.md#recovery) |
