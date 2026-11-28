# ADR 0013: One release pipeline and distribution through a Homebrew tap

Status: accepted (2026-11-28), amended by [ADR 0014](0014-tag-triggers-full-release.md); supersedes the workflow layout of [ADR 0008](0008-tag-driven-releases.md)

## Context

Releases need separated privileges, a deliberate publication step and an installation path that works for further
applications.

## Decision

- `release.yml` with four jobs: build, sign (environment `release-signing`), release, Homebrew. It replaces the
  former tag workflow and the separate signed workflow.
- A tag only builds and tests. Signing and publication are manual dispatches from `main`; publication takes an
  existing draft and a typed confirmation, so reviewed files are exactly the published files.
- Homebrew: central public tap `JoergBrors/homebrew-tap`. Casks are generated from the verified public download and
  proposed as pull requests; merging is manual. The reusable workflow `homebrew-sync.yml` also serves recovery.

## Alternatives

Publishing on tag push (no review); committing to the tap's `main` directly; the official homebrew-cask repository
(has notability requirements).

## Consequences

A release needs two dispatches and one merge. The tap token must be maintained. Unsigned test DMGs are no longer
created on tags.
