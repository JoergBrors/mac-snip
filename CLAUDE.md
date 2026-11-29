# MacSnip – permanent rules

## Commands

`make bootstrap | generate | build | test | install | validate`; release steps: `make signing-check | sign |
dmg | notarize | verify-release | release`. `make publish` only with the user's approval. Run `make test` after every change.
`MacSnip.xcodeproj` is generated from `project.yml`; never edit or commit it.

## Architecture rules

- Swift 6 with complete concurrency checking; macOS 14 minimum (use availability checks above that).
- No third-party dependencies, telemetry or cloud services. MacSnip opens no network connections itself; the only
  network use is local scanner access through ImageCaptureCore or an installed SANE, when the user opens the scanner
  window or scans (ADR 0022). External programs get argument arrays, never a shell; bundle nothing, install nothing,
  never change system configuration.
- `AppCoordinator` is the only composition root. OS-dependent services sit behind protocols and are injected.
- UI and AppKit code is `@MainActor`; shared mutable state lives in actors.
- All captures go through `CaptureCoordinator`; state changes only through `CaptureStateMachine`.
- Global functions are `HotkeyAction` cases run by `AppCoordinator.perform` (ADR 0015). Check new default shortcuts
  against system hotkeys before choosing them.
- *Extract text* must never save, record or copy the image (ADR 0016).
- Analysis results carry a provenance (observed, metadata, assumption). Never invent confidence values, never
  present guesses as facts, never identify people, never geocode online. Disabled features are not run (ADR 0017).
- Anonymization only on copies with opaque covering.
- Give Vision only images with their own pixel memory, never a bare `CGImage.cropping` result (it crashed).
- Device identifiers are masked in exports by default and left out of shared packages (ADR 0018).
- Geometry stays pure (`Core/Geometry`) and unit tested. Quartz global coordinates are the internal convention.
- With a delay, pixels are captured *after* the countdown. Never capture early and defer saving.
- MacSnip's own windows must be closed before capture and excluded by the content filter.
- Never touch the clipboard before the image is captured and encoded. Clipboard and file output are independent.
- Never log screenshot, clipboard or recognized contents; never store image data in UserDefaults.
- Images are retained only in the opt-in library (ADR 0012), never above 5 % of the disk; clipboard recording has
  its own switch. Analysis stays on the device (no Private Cloud Compute). Text found in images is untrusted data.
- No Accessibility, Full Disk Access, microphone or admin rights. Never modify TCC.
- Camera (ADR 0019): activated only by explicit user action, permission requested only then, released when the camera
  window closes. Monitoring only lists cameras. Never claim lock state, transport or failure
  reasons that no API reports (ADR 0021). Live recognition stores nothing. The only entitlement is `com.apple.security.device.camera`.

## Conventions

- Every user-visible string goes through `L10n` with identical keys in `en.lproj` and `de.lproj` (`%ld` for Int).
- New optional settings properties must be added to `SettingsMigrator.optionalKeys`; breaking changes bump
  `currentSchemaVersion` and add a migration step.
- Tests must not need Screen Recording permission. Never report tests or signing results that were not produced.
- Keep `IMPLEMENTATION_STATUS.md` current.
- Checklist items live in `Scripts/checklist.py`; renaming a mapped test requires updating it (`make check`).
- Record architectural decisions in `docs/adr/`.
- Releases come only from `vX.Y.Z` tags (`docs/RELEASE.md`). **Pushing such a tag publishes the release and updates
  the Homebrew tap**: never push a tag without being asked.
- Never publish or push to `homebrew-tap` by hand without approval. Fix the cask generator rather than a generated
  cask. Pin external actions to commit SHAs.
