# ADR 0014: A version tag triggers the complete release

Status: accepted (2026-11-28); amends [ADR 0013](0013-release-pipeline-and-homebrew.md)

## Context

The owner wants a release, including the Homebrew update, from nothing but pushing a version tag. ADR 0013 required
two manual dispatches and a manual merge in the tap.

## Decision

Pushing `vX.Y.Z` runs build, signing, publication and the Homebrew update. The cask is pushed directly to the tap's
`main` after style, audit, download and installation tests. The approval of the `release-signing` environment stays
as the single manual step; its deployment rules additionally allow tags `v*`. The manual draft and publish modes
remain for review and repetition.

## Alternatives

No approval at all (rejected by default: a pushed tag alone would use the signing certificate); pull request with
automatic merge (more repository configuration, no human review either).

## Experience

Release 1.3.0 was the first complete run. The first attempt stopped before signing (different OpenSSL output on the
runner); nothing was published, and the tag was moved after the fix.

## Consequences

A pushed tag publishes. There is no review of release files or cask before users receive them. A faulty release is
corrected by a new version.
