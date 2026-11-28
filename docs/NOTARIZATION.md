# Notarization

## Local profile (once)

Create an app-specific password at <https://account.apple.com>, then run this yourself; it prompts for it and
stores it only in your Keychain:

```bash
xcrun notarytool store-credentials "AC_NOTARY" --apple-id "YOUR_APPLE_ID" --team-id "5QH4WD6887"
```

## Usage

```bash
make notarize ARTIFACT=dist/MacSnip.app         # first: the signed app
make dmg && make notarize                       # then: the DMG built from it
make notarize ARTIFACT=dist/MacSnip-1.0.0-arm64.pkg
```

The script validates the credentials, requires a Developer ID signature, submits, waits, parses the JSON result,
requires `Accepted`, staples and validates. The submission is stored in `dist/notarization/submission.json`
(`submission-pkg.json` for a PKG). On rejection Apple's log is saved next to it. Exit code 2 means credentials
are missing; nothing is reported as notarized in that case.

The app is notarized and stapled before packaging, so the installed copy carries its own ticket and passes
`syspolicy_check` without relying on an online lookup. A release therefore needs two submissions (three with a
PKG). The app's result is stored in `submission-app.json`.

## GitHub Actions

Create a team API key in App Store Connect (Users and Access → Integrations) and store:

```bash
base64 -i AuthKey_XXXXXXXXXX.p8 | gh secret set NOTARY_KEY_P8_BASE64
gh secret set NOTARY_KEY_ID
gh secret set NOTARY_ISSUER_ID
```

## Troubleshooting

| Symptom | Remedy |
| --- | --- |
| profile not found | run `store-credentials` with the same profile name |
| 401 or 403 | check password or key, team and pending agreements in the developer account |
| `Invalid` | read `dist/notarization/log-<id>.json`: typically missing timestamp, Hardened Runtime or unsigned nested code |
| stapling fails | wait a few minutes and rerun `xcrun stapler staple` |
