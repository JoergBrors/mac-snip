# Release architecture

```mermaid
flowchart TD
  Owner([Owner]) -->|push tag vX.Y.Z or dispatch| Pipeline
  subgraph Pipeline[mac-snip: release.yml]
    Build[1 Build and test<br/>no credentials] -->|unsigned app + SHA-256| Sign
    Sign[2 Sign and notarize<br/>environment release-signing<br/>owner approval] -->|DMG, checksums, report| Draft
    Draft[3 GitHub release<br/>contents: write] -->|mode=draft| D[(Draft release)]
    D -->|tag run: automatically<br/>manual: mode=publish| Public[(Public release)]
    Public --> Sync[4 homebrew-sync.yml<br/>validate, test install, push]
  end
  Apple[(Apple timestamp and notary service)] <--> Sign
  Sync -->|HOMEBREW_TAP_TOKEN: push| Main
  subgraph Tap[homebrew-tap]
    Main[(main: Casks/)] --> Validate[validate.yml<br/>macOS 15 and 26]
  end
  Main --> User([brew install --cask joergbrors/tap/macsnip])
  Public -->|download, SHA-256 verified| User
```

## Trust boundaries

| Job | Credentials | Runs repository code from |
| --- | --- | --- |
| Build and test | none (read-only token) | the tag or branch |
| Sign and notarize | Developer ID certificate, notary API key | the built commit, which must be part of `main` |
| GitHub release | `GITHUB_TOKEN` with `contents: write` | the tag or `main` |
| Homebrew | `HOMEBREW_TAP_TOKEN` only in the push step | the tag or `main`; the cask is validated in an earlier step without it |
| Tap validation | read-only job token for trusted changes | the tap |

Privileged jobs require the repository owner as actor and either a version tag that is part of `main` or a manual
dispatch from `main`. The signing job additionally waits for approval. External actions are pinned to commit SHAs.
One release pipeline and one Homebrew update run at a time. Published files are never replaced and nothing is
force-pushed.

## Residual risks

- Anyone with write access can change workflows on `main`; the signing approval and review are the safeguards.
- The signing job runs build scripts of the repository while the keychain is unlocked.
- Tools installed with Homebrew in CI (XcodeGen, create-dmg) are not pinned to a version.
- A cask is Ruby code executed on users' machines. It reaches the tap without human review; it is generated from
  validated values and tested before the push.
