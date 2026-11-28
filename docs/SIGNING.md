# Code signing

## Certificates

| Certificate | Used for | Needed |
| --- | --- | --- |
| Apple Development | Debug builds and local installs | recommended |
| Developer ID Application | distributed app and DMG | required for releases |
| Developer ID Installer | optional `.pkg` | only for PKG |

Both teams are `5QH4WD6887`. The team ID is the certificate's organizational unit; `TQTM6C9BK5` in the
development certificate's name identifies the member and must not be used as `DEVELOPMENT_TEAM`.

## Initial setup

1. Keychain Access → Certificate Assistant → *Request a Certificate From a Certificate Authority* → save to disk.
2. <https://developer.apple.com/account/resources/certificates> → **+** → *Developer ID Application* (and, if a PKG
   is wanted, *Developer ID Installer*); choose the G2 intermediate when asked. Usually only the Account Holder can.
3. Double-click each `.cer` on the Mac that created the request (it holds the private key).
4. If an identity is not valid, the intermediate is probably missing:

```bash
curl -fsSLO https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer
security import DeveloperIDG2CA.cer -k ~/Library/Keychains/login.keychain-db
```

Development certificates may need `AppleWWDRCAG3.cer` from the same site. Never change trust settings.

## Validation

```bash
make doctor
make signing-check
security find-identity -v                 # all identities, including Installer
security find-identity -v -p codesigning  # code signing identities
```

`signing-check` validates team, chain, expiry, private key access, entitlements and notarization credentials.

## Configuration

Defaults are in `config/signing.env.example`. Override in `config/signing.env` (ignored by Git) or through the
environment; environment variables win. Identities are resolved to SHA-1 fingerprints.

| Build | Signature |
| --- | --- |
| Xcode Debug / Release | `project.yml` settings (Apple Development / Developer ID Application) |
| `make build-debug` | Apple Development when available, otherwise `MacSnip Local` or ad-hoc |
| `make build-release`, `make install` | local signature only; no secure timestamp |
| `make sign` | Developer ID, Hardened Runtime, secure timestamp, nested code first |
| tests | ad-hoc |

The only entitlement is `com.apple.security.device.camera`: no `get-task-allow` and no Hardened Runtime exceptions in
releases. `signing-check` rejects any other key; `verify-release` requires the camera entitlement.

## Screen Recording permission and updates

Debug builds use `app.macsnip.MacSnip.debug` (“MacSnip Debug”) and therefore have a separate entry
([ADR 0011](adr/0011-separate-debug-identifier.md)). Local Release builds (`make install`) share the release
identifier; `make install` asks before replacing a Developer ID build (`REPLACE=1` skips the question).

macOS stores the permission against the app's code requirement. Updates keep it while bundle identifier and
signing identity type and team stay the same. Switching a Mac between a development build and a Developer ID
build changes the requirement: remove the entry, run `tccutil reset ScreenCapture app.macsnip.MacSnip` and
grant again. Renewing a Developer ID certificate for the same team is expected to keep the permission; verify
this with the first renewed release.

## Certificates and GitHub

Never commit a `.p12`, `.p8` or password, not even to a private repository: history keeps it, and every clone
contains it. For CI use **GitHub Actions secrets**:

- values are encrypted, masked in logs and cannot be read back in the web interface or API;
- they are not passed to pull requests from forks;
- but workflows in the repository can use them, so **anyone with write access could extract them**. Keep write
  access to yourself, review workflow changes and third-party actions, and revoke the certificate if in doubt.

### Protected environment

The Apple secrets belong in the environment **`release-signing`**, not in the repository secrets. It requires the
owner's approval for every run, does not let administrators bypass it and only accepts runs from `main` and from
tags `v*`. The signing
job of `release.yml` is the only job that names it ([GITHUB-SIGNING.md](GITHUB-SIGNING.md)). A person with write
access could still change a workflow on `main`, so approve only runs whose commit you have checked.

Export yourself: Keychain Access → *My Certificates* → certificate with key → export as `.p12` with a strong,
unique password, outside the repository. Then set each secret **for the environment**:

```bash
base64 -i /path/outside/repo/DeveloperID_Application.p12 \
  | gh secret set DEVELOPER_ID_CERT_P12_BASE64 --env release-signing
gh secret set DEVELOPER_ID_CERT_PASSWORD --env release-signing
base64 -i /path/outside/repo/AuthKey_XXXXXXXXXX.p8 | gh secret set NOTARY_KEY_P8_BASE64 --env release-signing
gh secret set NOTARY_KEY_ID --env release-signing
gh secret set NOTARY_ISSUER_ID --env release-signing
```

Repository secrets of the same names must not exist. The CI pipeline builds no PKG; use `make pkg` locally with an
Installer certificate. Remove the exported files afterwards or keep them in a secure backup. Releases are started as
described in [RELEASE.md](RELEASE.md#github-actions).

## Renewal

Create a new certificate before the old one expires (`signing-check` warns 30 days ahead), install it, set its
name in the configuration if two are valid, and update the GitHub secrets. Do not revoke a Developer ID
certificate for routine renewal: revocation can stop already distributed software from opening.

## Troubleshooting

| Symptom | Remedy |
| --- | --- |
| `0 valid identities` but listed without `-v` | install the missing intermediate |
| `no identity found` | use the fingerprint (the scripts do); check the keychain search list |
| several identities for the team | set the exact name or remove the ambiguity in the configuration |
| codesign hangs or asks repeatedly | choose *Always Allow* in the keychain dialog |
| timestamp error | Apple's timestamp server needs network access; retry |
