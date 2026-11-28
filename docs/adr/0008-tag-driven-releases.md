# ADR 0008: Releases only from version tags

Status: superseded by [ADR 0013](0013-release-pipeline-and-homebrew.md) and [ADR 0014](0014-tag-triggers-full-release.md)

Still valid: only `vX.Y.Z` tags create releases, and the tag must equal `MARKETING_VERSION`. The workflow described
below no longer exists.

## Amendment

Releases are created as **drafts** only. The tag workflow builds unsigned test DMGs; Developer ID signing and
notarization are a separate manual workflow (`release-signed.yml`) or the local `make release` and
`make publish`. Publishing is always a deliberate step. This supersedes the publishing behaviour below.

## Context

Ordinary commits must not create installers or releases.

## Decision

`release.yml` triggers solely on `vX.Y.Z` tags, verifies the tag against `MARKETING_VERSION`, tests, builds
arm64 and universal DMGs and creates a GitHub release. `build.yml` only checks, tests and analyzes. Write
permission exists only in the release job. Both macOS jobs use the Xcode 27.2 runner used in development.

## Alternatives

Releasing from `main` (unintended releases); manual uploads (not reproducible).

## Consequences

A wrong tag must be deleted and recreated. macOS runner minutes of private repositories are billed at a higher
rate than Linux minutes.
