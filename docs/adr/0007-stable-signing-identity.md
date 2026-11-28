# ADR 0007: Stable signing identity for local builds

Status: accepted (2026-11-28); Debug identity changed by [ADR 0011](0011-separate-debug-identifier.md)

## Context

macOS binds the Screen Recording permission to the code requirement. For ad-hoc builds that is the cdhash, so a
granted entry stopped matching after a rebuild (observed: TCC error -67050 although the switch was on).

## Decision

Build scripts use an Apple Development or `MacSnip Local` identity when present, selected by SHA-1 fingerprint
(a name with an umlaut was not found by `codesign`). Debug and Release then shared one designated requirement; since ADR 0011 each has its own bundle identifier.
`CODESIGN_IDENTITY` overrides; `-` forces ad-hoc. Team and identity names come from
`config/signing.env.example` ([ADR 0009](0009-distribution-certificate.md)).

## Consequences

One-time removal of stale permission entries when the identity changes. Test builds stay ad-hoc; rebuild with
`make build` before attaching to a Debug app after tests.
