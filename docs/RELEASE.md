# Releases

Setup: [SIGNING.md](SIGNING.md) and [NOTARIZATION.md](NOTARIZATION.md). Signing runs on macOS, never in Docker.

## Local production release

1. Set `MARKETING_VERSION` (semantic version) and raise `CURRENT_PROJECT_VERSION` in `project.yml`; update
   `CHANGELOG.md`; commit.
2. `make release` runs doctor, signing check, tests, build, sign, app notarization, DMG, DMG
   notarization, optional PKG and verification. It stops at the first failure and publishes nothing.
3. Review `dist/RELEASE-REPORT.md` and test the DMG on a Mac.
4. After approval, tag and publish:

```bash
git tag -a v1.0.0 -m "MacSnip 1.0.0"
git push origin main v1.0.0        # also starts the unsigned draft workflow
make publish                       # asks for confirmation; uploads to the draft release
```

`make publish` requires a clean tree, the tag at `HEAD` and on `origin`, and a passing verification. It only
creates or updates a **draft**; publish it on GitHub. A report from `make release` made before committing says so.

Universal build: `APP_ARCHITECTURE=universal make release` (publish with the same variable).

Single steps (`make dmg` must follow the app notarization):

```bash
make build-release sign
make notarize ARTIFACT=dist/MacSnip.app
make dmg notarize verify-release
```

## Release notes

Write `docs/releases/v<version>.md` (German and English) and commit it before tagging. After `make publish`:

```bash
gh release edit v<version> --notes-file docs/releases/v<version>.md
```

Remove the `-unsigned` files of the tag workflow from the draft, then publish it.

## Output

`dist/`: `MacSnip.app`, `MacSnip-<version>-<arch>.dmg` (and `.sha256`), optional `.pkg`, `SHA256SUMS.txt`,
`RELEASE-REPORT.md`, `notarization/`.

`make verify-release` checks the DMG and the app inside it and exits non-zero unless everything passes,
including notarization, stapling, Gatekeeper and `syspolicy_check`.

## GitHub Actions

| Workflow | Trigger | Result |
| --- | --- | --- |
| `build.yml` | commit, pull request | checks, tests, analysis |
| `release.yml` | tag `vX.Y.Z` | **draft** release with `-unsigned` test DMGs; no secrets |
| `release-signed.yml` | manual, with a tag | signs, notarizes, verifies; replaces files in the draft |

```bash
gh workflow run release-signed.yml -f tag=v1.0.0
```

The run waits until the owner approves the `release-signing` environment.

Neither workflow publishes a release. Certificates are imported into a temporary keychain that is deleted
afterwards.

## Installation for users

Open the DMG, drag MacSnip onto *Applications*, eject, start it and grant Screen Recording. With a PKG, run the
installer.

## Troubleshooting

| Symptom | Remedy |
| --- | --- |
| tag differs from version | delete the tag, fix `project.yml`, tag again |
| `create-dmg` layout missing | allow the terminal to control Finder; see `build.noindex/create-dmg.log`. A plain DMG is the fallback |
| `NOT RELEASABLE` | see the failed rows and `dist/notarization/verification.log` |
| draft already published | publish a new version instead |
