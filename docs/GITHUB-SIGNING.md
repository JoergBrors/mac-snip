# Signing in GitHub Actions

## Environment `release-signing`

Required reviewer: the owner; administrators cannot bypass it. Deployments are allowed from the branch `main` and
from tags matching `v*`. Each release waits for one approval. Removing the required reviewer would make releases run
without any click, but then anyone able to push a tag could use the signing certificate.

| Secret (environment) | Content |
| --- | --- |
| `DEVELOPER_ID_CERT_P12_BASE64` | Base64 of the Developer ID Application certificate with key (`.p12`) |
| `DEVELOPER_ID_CERT_PASSWORD` | its export password |
| `NOTARY_KEY_P8_BASE64` | Base64 of the App Store Connect API key (`.p8`) |
| `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` | identifiers of that key |

| Secret (repository) | Content |
| --- | --- |
| `HOMEBREW_TAP_TOKEN` | see [HOMEBREW.md](HOMEBREW.md#token) |

| Repository variable | Value |
| --- | --- |
| `APPLE_TEAM_ID` | `5QH4WD6887` |
| `APPLE_SIGNING_IDENTITY` | the Developer ID Application identity name |
| `HOMEBREW_TAP_REPOSITORY` | `JoergBrors/homebrew-tap` |
| `HOMEBREW_CASK_NAME` / `HOMEBREW_CASK_PATH` | `macsnip` / `Casks/macsnip.rb` |

Set environment secrets with `gh secret set NAME --env release-signing` (see
[SIGNING.md](SIGNING.md#certificates-and-github)).

## What the signing job does

Verifies the build artifact's checksum; creates a keychain with a random password in a private temporary directory;
imports the certificate and deletes the `.p12`; checks chain, team and key access (`make signing-check`); signs
nested code first with Hardened Runtime and timestamp; writes the `.p8` only for the notarization step; notarizes
and staples app and DMG; verifies and reports; deletes keychain and credential files even after failures.

## Renewal

Certificate: see [SIGNING.md](SIGNING.md#renewal), then update both certificate secrets. API key: create a new one,
update the three notary secrets, revoke the old key.

## Troubleshooting

| Symptom | Remedy |
| --- | --- |
| job waits | approve it (*Review deployments*) |
| "not allowed to deploy" | the environment needs the tag rule `v*` and the branch rule `main` |
| `security import` fails | wrong password or damaged Base64 |
| identity not valid | the `.p12` lacks the key, or the certificate expired |
| notarization rejected | download the artifact `notarization-logs` |
