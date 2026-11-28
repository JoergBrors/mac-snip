# Releases and distribution

## Which certificate?

| Certificate | Purpose | Usable for distribution | Requires |
| --- | --- | --- | --- |
| Ad-hoc (`-`) | local experiments | no; Gatekeeper rejects it | nothing |
| Self-signed (`MacSnip Local`) | stable local identity | no | nothing |
| Apple Development | development on your own devices | **no**; cannot be notarized | Apple ID |
| **Developer ID Application** | **apps and DMGs distributed outside the App Store** | **yes**, together with notarization | paid Apple Developer Program |
| Developer ID Installer | signed `.pkg` installers | not needed for a DMG | paid program |
| Apple Distribution / Mac App Distribution | App Store submission | not applicable (MacSnip is not sandboxed) | paid program |

**Use a Developer ID Application certificate and notarize the DMG.** In an organization team, only the Account
Holder can create it.

## Create a release

1. Set `MARKETING_VERSION` (and raise `CURRENT_PROJECT_VERSION`) in `project.yml`; update `CHANGELOG.md`.
2. Commit, push and wait for CI to pass.
3. Tag exactly that version and push the tag:

```bash
git tag -a v1.0.0 -m "MacSnip 1.0.0"
git push origin v1.0.0
```

Only a `vX.Y.Z` tag starts `release.yml`. Commits and pull requests run tests and checks, never packaging.
The workflow fails if the tag differs from `MARKETING_VERSION`. It publishes arm64 and universal DMGs with
SHA-256 files. Without a notarized build the release is marked **pre-release** and says so.

## Set up signing in GitHub

1. Create the certificate: Xcode → Settings → Accounts → Manage Certificates → + → *Developer ID Application*.
2. Keychain Access → *My Certificates* → export that certificate with its private key as `.p12`.
3. App Store Connect → Users and Access → Integrations → App Store Connect API → create a **team** key.
   Download the `.p8` (possible only once); note Key ID and Issuer ID.
4. Store the secrets (`gh` reads values from standard input, so they stay out of the shell history):

```bash
base64 -i DeveloperID.p12 | gh secret set DEVELOPER_ID_CERT_P12_BASE64
gh secret set DEVELOPER_ID_CERT_PASSWORD
base64 -i AuthKey_XXXXXXXXXX.p8 | gh secret set NOTARY_KEY_P8_BASE64
gh secret set NOTARY_KEY_ID
gh secret set NOTARY_ISSUER_ID
```

| Secret | Content |
| --- | --- |
| `DEVELOPER_ID_CERT_P12_BASE64` | Base64 of the `.p12` |
| `DEVELOPER_ID_CERT_PASSWORD` | export password |
| `NOTARY_KEY_P8_BASE64` | Base64 of the API key |
| `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` | identifiers of that key |

The identity name is read from the imported certificate. An Apple Development certificate is rejected by the
workflow. Never commit certificates or keys.

## Local release

```bash
xcrun notarytool store-credentials macsnip-notary   # once, interactive
CODESIGN_IDENTITY="<fingerprint of your Developer ID Application identity>" make dmg
NOTARY_PROFILE=macsnip-notary make notarize
```

For a universal build, prefix both `make` commands with `UNIVERSAL=1`.

## Verify a download

```bash
shasum -a 256 -c MacSnip-1.0.0-arm64.dmg.sha256
xcrun stapler validate MacSnip-1.0.0-arm64.dmg
spctl -a -vv /Applications/MacSnip.app      # expected: accepted, source=Notarized Developer ID
```

## Troubleshooting

| Symptom | Cause and remedy |
| --- | --- |
| `0 valid identities found` after import | intermediate certificate missing; install it from apple.com/certificateauthority |
| `no identity found` | pass the SHA-1 fingerprint instead of a name containing non-ASCII characters |
| Permission lost after an update | signing identity changed; remove the old entry and grant again |
| Notarization not accepted | `xcrun notarytool log <submission id>` with the same credentials |

Changing from a development certificate to Developer ID changes the app's identity once: users of earlier builds
must grant Screen Recording again.
