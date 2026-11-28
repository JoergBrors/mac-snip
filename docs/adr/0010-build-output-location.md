# ADR 0010: Keep intermediate app bundles out of Spotlight

Status: accepted (2026-11-28)

## Context

Several build copies appeared as separate apps and complicated permissions.

## Decision

Intermediate output goes to `build.noindex/`; Debug apps stay there; `make install` removes the staged copy in
`dist/` and unregisters build products.

## Consequences

`dist/MacSnip.app` exists after `make release` or `make dmg` until installation or cleanup.
