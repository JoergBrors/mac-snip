# ADR 0006: No App Sandbox, Hardened Runtime for releases

Status: accepted (2026-11-28)

## Context

Distribution is planned outside the Mac App Store.

## Decision

No sandbox entitlement. Release builds enable the Hardened Runtime without exceptions. Folder access is already
stored as a security-scoped bookmark to ease a later change.

## Consequences

App Store distribution would need sandboxing and verification of every file and capture path.

Update 2026-11-29: [ADR 0019](0019-camera-and-continuity-camera.md) adds the camera entitlement; the app remains unsandboxed.
