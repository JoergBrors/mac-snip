# ADR 0009: Distribute with Developer ID and notarization

Status: accepted (2026-11-28); signing and notarization verified locally

## Context

MacSnip is distributed outside the Mac App Store. Gatekeeper requires Developer ID signatures and notarization.
Development builds need a separate, stable identity.

## Decision

- **Developer ID Application** (team `5QH4WD6887`) signs the app and the DMG, with Hardened Runtime and secure
  timestamp. Mandatory for releases.
- **Developer ID Installer** signs an optional PKG. It is detected independently; without it PKG creation is
  skipped and the DMG release continues.
- **Apple Development** (same team) signs Debug builds and local installs only.
- The app is notarized and stapled first, then the DMG built from it (otherwise `syspolicy_check` reports a
  missing ticket on the installed app).
- Distributed files are notarized and stapled; `verify-release` must pass before publishing.
- Signing is a separate step after compiling, so builds and tests work without distribution certificates.
- In CI, certificates exist only as GitHub Actions secrets and in a temporary keychain.

## Alternatives

Signing during `xcodebuild` only (couples every build to the distribution key); committing certificates (rejected:
secrets in history); PKG as the only format (needs a second certificate, no benefit for a single app).

## Current state

Application identity valid. An arm64 app and DMG were notarized, stapled and passed all verification checks on
2026-11-28. No Installer identity exists, so no PKG has been produced. The CI signing workflow has not run.

## Consequences

Requires the paid Apple Developer Program. Moving a Mac from a development build to a Developer ID build requires
granting Screen Recording again. See [SIGNING.md](../SIGNING.md).
