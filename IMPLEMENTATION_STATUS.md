# Implementation status (2026-11-29)

Latest published release: **1.8.0** (2026-11-29), which first publishes 1.4.0 to 1.7.0 as well.

## 1.9.0: translation of extracted text

- Implemented per [ADR 0023](docs/adr/0023-text-translation.md) in the *Extract text* result window.
- 2026-12-01: `make test`: 232 tests, 8 skipped, 0 failures, including one live English to German translation with the
  on-device model.
- **Not verified:** the controls in the running app, long texts and other languages with the real model.

## 1.8.0: scanners

- Implemented per [ADR 0022](docs/adr/0022-scanner-providers.md): provider interface, ImageCaptureCore and SANE
  providers, scanner window, document processing, searchable PDF.
- `make test`: 223 tests, 7 skipped, 0 failures, including one live run against a Samsung M267x/287x (discovery and
  capabilities only).
- Fixed after the real scans: scan area per source; paper *automatic* limits the feeder to regional paper length.
  One real feeder sheet before the fix gave a searchable PDF; the new paper default has not been tried with a sheet.
- 2026-11-29: the user reported that everything works so far and approved publication.
- Real three-sheet feeder scan showed a hang after `scanimage` ended; fixed (`ProcessRunner`).
- Current preparation: local `make release` of commit `1b13682`: arm64 app and DMG accepted by the notary service,
  RELEASABLE; `make check` passed (225 tests, 8 skipped, 0 failures).
- Superseded, contains the hang: local `make release` of commit `5f34f6f`: arm64 app and DMG accepted by the notary service,
  RELEASABLE; `make check` passed (224 tests, 8 skipped, 0 failures).
- Superseded: local `make release` of commit `03cd2ce`: arm64 app and DMG accepted by the notary service, RELEASABLE. Not
  published.
- The first `make check` before that commit failed once (3 assertions in `testModelDoesNotInventLandmarksOrLogos`:
  the system language model reported its features unavailable; run took 197 s). The release build's tests and a
  repeated `make check` passed (223 tests, 8 skipped, 0 failures).
- Later: one real flatbed scan through `SANEProvider` transferred a page (details in docs/TESTING.md, S1). One
  unrelated model test (`testAppleIntelligenceDescribesAPictureWithoutText`) failed in that run and passed in the next.
- **Not verified:** several feeder sheets, preview, feeder, cancellation on a device, ImageCaptureCore with a
  device, the scanner window in the running app, crop on real documents, the release build's network access.
- **Not implemented:** own eSCL and WSD clients, own network discovery, SANE connection monitoring and connection
  notifications, diagnostics beyond capabilities and provider messages, documents as one multi-page history entry,
  automatic installation of dependencies.

## 1.7.0: camera monitoring and notifications

- Implemented per [ADR 0021](docs/adr/0021-camera-monitoring-and-notifications.md).
- Superseded by 1.8.0: local `make release` of commit `91c1df5`: arm64 app and DMG accepted by the notary service, RELEASABLE.
- `make test`: 209 tests, 7 skipped, 0 failures. Mock camera only; the camera settings tab was checked as a rendered
  screenshot.
- **Not verified:** real system events, menu indicator, notifications, diagnostics values and reconnection in the
  running app (C15 to C18 in [docs/TESTING.md](docs/TESTING.md)).

## 1.6.0: camera and Continuity Camera

- Implemented per [ADR 0019](docs/adr/0019-camera-and-continuity-camera.md).
- **Crash found by the user** with a real camera: `capturePhoto(with:delegate:)` raised an exception (SIGABRT). The
  exception text was not captured. Changed: photo dimensions are set after the session starts, settings are limited
  to what the output allows, exceptions are caught and the video frame is used. `make test`: 198 tests, 7 skipped,
  0 failures. **The fix has not been confirmed with a camera.** The iPhone appeared in discovery after a delay on the
  user's Mac (also absent in QuickTime Player before).
- Wireless resilience per [ADR 0020](docs/adr/0020-wireless-camera-resilience.md): health check, reconnection,
  switching; additionally an inactive video connection no longer reaches the capture call. Tested with the mock camera.
- Superseded by 1.7.0: local `make release` of commit `525f0df`: arm64 app and DMG accepted by the notary service,
  RELEASABLE. `make check` passed (202 tests, 7 skipped, 0 failures).
- Superseded, contains the crash: local `make release` of commit `2bbc267`: arm64 app and DMG accepted by the notary service, RELEASABLE; camera
  entitlement present.
- `make check`: 196 tests, with 7 tests skipped and 0 failures. Camera tests use a mock camera, generated PDFs and a private pasteboard.
- Earlier check on this Mac: one external camera listed, no iPhone visible, camera permission not yet requested.
- **Not verified:** no camera has been opened by this code. Preview, still capture, video fallback, rotation, live
  reading, the device import menu (including whether macOS fills it for a menu bar app), any iPhone or iPad, the
  release build's camera access, macOS 14 to 26, CI. See the checks C1 to C10 in [docs/TESTING.md](docs/TESTING.md).

## 1.5.0: orientation, codes, hardware inventory

- Implemented per [ADR 0018](docs/adr/0018-orientation-codes-and-hardware-inventory.md).
- Local `make release` of commit `ac346a1`: arm64 app and DMG accepted by the notary service, RELEASABLE.
- `make check`: 183 tests, with 7 tests skipped and 0 failures. Synthetic labels with CoreImage-generated QR and Code128 codes were read by real Vision at
  0, 90, 180 and 270 degrees; the anonymized rotated label revealed no serial number, MAC or code.
- Found by testing and fixed: a MAC address produced a false "1 A" specification; redaction margins grew with the
  line length for vertical text.
- **Not verified:** photographs of real labels, EAN/UPC symbols decoded from an image (parser and checksum tested
  only), product recognition quality, export dialogs and new views in the running app, macOS 14 to 26, CI.

## 1.4.0: advanced on-device analysis

- Implemented per [ADR 0017](docs/adr/0017-advanced-on-device-analysis.md).
- **Crash found by the user** in the debug build (23:50): `EXC_BAD_ACCESS` while classifying an object crop of a
  decoded image. Reproduced outside the app with PNG and TIFF; fixed by giving Vision crops with their own memory;
  regression test added. The prepared build below predates the fix and must not be shipped.
- Superseded, contains the crash: local `make release` of commit `3c60cae`: arm64 app and DMG accepted by Apple's notary service, verdict
  RELEASABLE. Preparation only; the published files will be built by the release pipeline.
- `make check`: 167 tests, 7 live checks skipped, 0 failures. Real runs on this Mac (synthetic pictures): e-mail and
  IBAN found and unreadable after anonymization; the model returned no landmarks, logos or places for a shopping list
  and descriptions in both languages, but also an unnecessary symbolism sentence.
- **Not verified:** recognition quality on photographs (landmarks, logos, objects, faces, license plates), performance
  on large images, the new windows and settings tab in the running app, macOS 14 to 26, CI for these changes.

## 1.4.0: eleven global shortcuts and on-demand actions

- Shortcuts ⌃⌥W E R A T D H F O I V with settings, text extraction, capture and analyze, clipboard analysis, ranked
  smart search; ADR 0015 and 0016; documentation and ADRs revised.
- Conflict check on the development Mac: none among 173 enabled system hotkeys, all registered exclusively.
- `make check`: 147 tests, with 7 tests skipped and 0 failures. Analysis window appearance checked once from a rendered screenshot.
- Fixed after user feedback on text extraction: it applied the screenshot delay, ran a full analysis instead of text
  recognition only, and its window could stay hidden behind the active app. Measured on this Mac: first recognition
  after model preparation 23.6 s, later 0.1 to 0.5 s; a warm-up now runs after launch. The fix has not been tried
  on screen.
- **Not verified:** pressing the new shortcuts in the running app, the new menu entries and settings tab, text
  extraction and analysis windows on screen, the quality of the similar-word search, the paste permission prompt.

## Releases

| Version | Tag commit | Published files verified |
| --- | --- | --- |
| [1.8.0](https://github.com/JoergBrors/mac-snip/releases/tag/v1.8.0) | `434d5db` | yes; pipeline run 46210866360, signing approved by the owner; tap updated |
| [1.3.0](https://github.com/JoergBrors/mac-snip/releases/tag/v1.3.0) | `c735390` | yes; built, signed, notarized and published by `release.yml` run 46195005153 |
| [1.2.0](https://github.com/JoergBrors/mac-snip/releases/tag/v1.2.0) | `95543fc` | yes; built locally |
| [1.1.0](https://github.com/JoergBrors/mac-snip/releases/tag/v1.1.0) | `4f68895` | yes; built locally |
| [1.0.0](https://github.com/JoergBrors/mac-snip/releases/tag/v1.0.0) | `106081a` | yes; built locally |

1.3.0: the first pipeline run stopped before signing (the runner's OpenSSL printed certificate subjects differently);
fixed, and the tag was moved before any release existed. The user approved the signing job. The tap received
`macsnip 1.3.0` (commit `6485b55`) and its validation, including installation on macOS 15 and 26, succeeded.

## Infrastructure

- `JoergBrors/mac-snip` is public. Signing secrets only in the environment `release-signing` (owner approval,
  `main` and tags `v*`); `HOMEBREW_TAP_TOKEN` as repository secret, write access proven by the 1.3.0 update.
- Tap `JoergBrors/homebrew-tap`, cask `macsnip`.
- Environment: macOS 27.2.1 arm64, Xcode 27.2, Swift 6.4.2, XcodeGen 2.49.0.

## Verification history

- `make check-live` (before 1.0.0): checklist items 6–12 and 21 passed in the second run; not rerun for later
  versions.
- The user reported passing tests for the image history and sharing (1.1.0), About window and game (1.2.0), movable
  countdown window (1.3.0), and a working Screen Recording permission.
- Behaviour on macOS 14 to 26, performance and memory with many or large images, and x86_64 are not verified.

## Pending

- Manual column of the checklist in [docs/TESTING.md](docs/TESTING.md): not filled in.
- Universal build and PKG are not published (no Developer ID Installer certificate).
- Annotation editor (optional): not implemented. Linux Swift tests (optional): not implemented.
- A report that ⌘V did not paste was never reproduced; a swapped ⌘/⌥ keyboard explained later symptoms.

## Known limitations

- Not sandboxed. Ad-hoc signed builds may lose the Screen Recording permission after a rebuild.
- Protected content appears black without a dedicated message.
- Window mode lists normal-level windows only. MacSnip's own windows are never captured.
- The delayed-capture frame does not follow a moved window; no frame with delay before selection.
- Escape cancels a countdown only if the countdown window has focus; use a capture shortcut or the menu.
- The selection overlay takes focus, so open menus may close: open them during the delay.
- Gaps between displays are transparent (black in JPEG); composed images are 8 bits per channel.
- Shortcuts of other applications cannot all be detected; VoiceOver and some window managers use ⌃⌥.
- AI results and similar-word search can be wrong.
