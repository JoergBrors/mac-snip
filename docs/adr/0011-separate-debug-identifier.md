# ADR 0011: Separate bundle identifier for Debug builds

Status: accepted (2026-11-28)

## Context

macOS keeps one Screen Recording entry per bundle identifier, bound to a code requirement. Debug (Apple
Development) and release (Developer ID) builds shared the identifier, so granting one broke the other (TCC
error -67050 while the switch was on).

## Decision

Debug uses `app.macsnip.MacSnip.debug` and the product name “MacSnip Debug”; the module name stays `MacSnip`.
The release identifier is unchanged. `make install` warns before replacing a Developer ID build.

## Alternatives

Signing Debug with Developer ID (uses the distribution key for daily work); resetting the permission after each
switch.

## Consequences

Debug has its own settings and permission. Image library folder and default screenshot folder are shared.
Both apps register the same shortcuts, so only one should run. Local Release builds still share the release entry.
