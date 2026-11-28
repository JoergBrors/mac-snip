# Homebrew distribution

Tap: <https://github.com/JoergBrors/homebrew-tap> (`joergbrors/tap`), cask `macsnip` in `Casks/macsnip.rb`.

```bash
brew tap joergbrors/tap
brew trust --cask joergbrors/tap/macsnip
brew install --cask joergbrors/tap/macsnip
brew upgrade --cask joergbrors/tap/macsnip
brew uninstall --cask joergbrors/tap/macsnip
```

## Configuration

Local defaults: `config/homebrew.env` (no secrets; the environment wins). In GitHub the repository variables
`HOMEBREW_TAP_REPOSITORY`, `HOMEBREW_CASK_NAME`, `HOMEBREW_CASK_PATH` and `APPLE_TEAM_ID` are used.

## Scripts (`Scripts/release/`)

| Script | Purpose |
| --- | --- |
| `verify-public-release.sh` | anonymous download; checksum, signature, notarization, Gatekeeper, version, architecture |
| `generate-homebrew-cask.sh` | writes a cask from validated values (`--dry-run` prints it) |
| `validate-homebrew.sh` | taps a local checkout temporarily and runs the tap's validation (`--install` optional) |
| `update-homebrew.sh` | verify, generate, validate, then push (`--direct`) or pull request; `--dry-run` pushes nothing |
| `test-homebrew-scripts.sh` | offline tests, part of `make validate` |

## Commands

| Command | Effect |
| --- | --- |
| `make homebrew-init` | clone the tap next to this repository, or check an existing checkout |
| `make homebrew-check` | verify the public release; show cask, variables and secret names |
| `make homebrew-generate` | write the cask into the local checkout |
| `make homebrew-validate` | style, audit, download of the local cask |
| `make homebrew-test CONFIRM=yes` | also install and uninstall in a temporary directory (may quit MacSnip) |
| `make homebrew-dry-run` | show what an update would change |
| `make homebrew-update CONFIRM=yes` | push the cask to the tap's `main` with your `gh` login |

## Automatic update

After publishing, `release.yml` calls `homebrew-sync.yml` with `target: main`: it verifies the public download,
generates the cask, runs style, audit, download and an installation test on the runner, and only then **pushes the
cask to the tap's `main`**. The tap's *Validate* workflow checks the push again. It refuses downgrades, never
force-pushes and does nothing when the version is already current. A pull request instead of a direct push is
available with `target: pull-request`.

## Token

Repository secret `HOMEBREW_TAP_TOKEN`: a fine-grained personal access token with

- resource owner `JoergBrors`, repository access **only `homebrew-tap`**,
- permission **Contents: read and write** (plus **Pull requests: read and write** for `target: pull-request`),
- an expiry date; note it and renew in time.

Create or change it under <https://github.com/settings/personal-access-tokens>, then store it without putting it on
the command line: `gh secret set HOMEBREW_TAP_TOKEN -R JoergBrors/mac-snip` (paste when asked). Changing a token's
repository access keeps its value; regenerating it requires storing the new value.

## Recovery

If only the Homebrew step failed, nothing needs rebuilding:

```bash
gh workflow run homebrew-sync.yml -f tag=vX.Y.Z -f target=main
```

or locally `make homebrew-update CONFIRM=yes`.

## Troubleshooting

| Symptom | Remedy |
| --- | --- |
| push fails with 403 | token permissions, repository access or expiry |
| `API rate limit exceeded` | set `HOMEBREW_GITHUB_API_TOKEN` (CI does) or wait |
| `untrusted tap` | `brew trust --cask joergbrors/tap/macsnip` |
| audit rejects the cask | fix the generator, not the generated file |
| checksum mismatch | do not publish; check whether a release file was replaced |

## Further applications

Copy `homebrew-lib.sh`, the four Homebrew scripts, `homebrew.sh`, `homebrew-sync.yml` and `config/homebrew.env`,
change the settings and repository variables, add the application to the tap README with a
`<!-- version:<token> -->` field, and give the token access only to the tap. `verify-public-release.sh` expects a
notarized `<App>-<version>-<arch>.dmg` and `SHA256SUMS.txt`.
