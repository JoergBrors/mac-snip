# ADR 0009: Distribute with Developer ID and notarization

Status: accepted as target (2026-11-28); not yet implemented because no Developer ID credentials exist

## Decision

Distributed builds are signed with **Developer ID Application**, use the Hardened Runtime and a secure timestamp,
and are notarized and stapled. Without those credentials the workflow publishes an ad-hoc signed pre-release that
states it is not notarized. Apple Development certificates are for development only.

## Consequences

Requires the paid Apple Developer Program. See [RELEASE.md](../RELEASE.md).
