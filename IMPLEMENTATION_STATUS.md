# Implementation status (2026-11-28, version 1.0.0)

## Release 1.3.0 (first complete tag release)

Published 2026-11-28: <https://github.com/JoergBrors/mac-snip/releases/tag/v1.3.0>, tag on commit `c735390`. Run
46195005153: build, sign and notarize (approved by the owner), publish and Homebrew update succeeded. The tap
received `macsnip 1.3.0` (commit `6485b55`, pushed with `HOMEBREW_TAP_TOKEN`, so its access is verified) and its
validation run 46195618750 succeeded. The public download was verified again locally: checksum, signature,
notarization, Gatekeeper, version, arm64. The tag was moved once after the failed first run described below, before
any release existed.

## First pipeline run for v1.3.0

Run 46193616912: build and test succeeded; signing stopped before signing because the runner's OpenSSL formats
certificate subjects differently and the team ID was read as empty. Nothing was published and the tap was not
changed. Fixed in `Scripts/release/lib.sh` (reproduced locally with OpenSSL 4.1.0), covered by
`test-signing-scripts.sh`.

## Capture Now

Button in the floating countdown; unit tested, not yet tried on screen. The window is now draggable, remembers its
position and avoids the capture area (placement, hit testing and persistence tested; the user reported on
2026-11-28 that their test passed). The release build job now checks that the
app version (shown in About) equals the version in `project.yml`.

## Tag-triggered release

A tag push is designed to publish and to push the cask to the tap (ADR 0014). Linted and locally dry-run only;
**no tag run has happened**.

## Homebrew and release pipeline (MacSnip changes not committed)

| Item | Actual result (2026-11-28) |
| --- | --- |
| Tap `JoergBrors/homebrew-tap` | existed empty; initialized and pushed (`8887cc7`, `1c366e1`) |
| Tap CI run 46191097704 | succeeded on macos-15 and macos-26 including install, verification, reinstall, uninstall of cask 1.2.0; first run failed (API rate limit), fixed |
| Public release 1.2.0 | verified from an anonymous download |
| `make homebrew-check`, `-validate`, `-dry-run` | passed; dry run: nothing to do |
| `make homebrew-test`, `-update` | not run locally (need confirmation) |
| `release.yml`, `homebrew-sync.yml` | linted only; **never run** (not pushed) |
| Local checks | `make test` 120 tests, 7 skipped, 0 failures; `make validate`, `make docker-check`, actionlint passed |
| Downgrade guard | `update-homebrew.sh --tag v1.1.0 --dry-run` refused |
| `HOMEBREW_TAP_TOKEN` access | **unverified** |

## Release 1.2.0

Published 2026-11-28: <https://github.com/JoergBrors/mac-snip/releases/tag/v1.2.0>, tag on commit `95543fc`. CI,
`release.yml` run 46185841872 and `make release` succeeded (120 tests, 7 live checks skipped); app and DMG
notarized, verdict RELEASABLE; the downloaded DMG matched its checksum, was stapled and accepted by Gatekeeper.
Live checks were not rerun. No universal build or PKG.

Release notes: [docs/releases/v1.2.0.md](docs/releases/v1.2.0.md). The user reported on 2026-11-28 that their test of
the About window and the easier game passed.

## About window

Own About window with author and version; Pong easter egg (five clicks on the icon). Game logic is unit tested;
playing it with mouse and keyboard has not been checked on screen. Made easier after user feedback (taller
player paddle, slower ball and computer, first to 5); a simulated casual player wins 20 of 20 matches.

## Repository

`JoergBrors/mac-snip` is **public** since 2026-11-28 (created as private). A history scan found no keys,
certificate files, passwords or e-mail address; name and team ID are visible. The environment `release-signing`
(owner approval, no admin bypass, `main` only) was created for the signed workflow, which has never run. The five
signing secrets are set for that environment and no repository secrets remain (checked 2026-11-28). Whether the
stored values work is unverified until the workflow runs.

## Release 1.1.0

Published 2026-11-28: <https://github.com/JoergBrors/mac-snip/releases/tag/v1.1.0>, tag on
commit `4f68895`. CI, `release.yml` run 46181157496 and `make release` succeeded (111 tests, 7 live checks
skipped); app and DMG notarized, verdict RELEASABLE; the downloaded DMG matched its checksum, was stapled and
accepted by Gatekeeper. Live checks were not rerun for this version. No universal build or PKG.

Release notes: [docs/releases/v1.1.0.md](docs/releases/v1.1.0.md). The user reported on 2026-11-28 that their test of
the new features passed.

The first CI run for 1.1.0 failed because the virtual machine could not load the text recognition model; that test
is now skipped on CI only when recognition returns nothing.

## Image library and on-device analysis

- Opt-in history with clipboard recording, 5 % disk cap, Vision and Apple Intelligence descriptions, browser,
  `metadaten.json` ([ADR 0012](docs/adr/0012-image-library-and-on-device-analysis.md)).
- `make check`: 102 tests, 7 live checks skipped, 0 failures. Includes real text recognition and one real
  on-device description with image input (macOS 27.2). Release and Debug builds succeed; minimum system stays 14.0
  with FoundationModels weakly linked.
- Browser appearance checked once from a rendered screenshot with sample data.
- Follow-up: image description from the model, one metadata file per image, sharing, and a fix for the preview
  and countdown panels being hidden while MacSnip is inactive (present in release 1.0.0).
- Sharing options (image only by default, description, recognized text, embedded IPTC/XMP, ZIP package) and
  copying text. `make check`: 111 tests, 7 live checks skipped, 0 failures. The share menu and delivery to receiving
  apps have not been tried on screen.
- **Not verified:** use of the feature in the running app, the macOS paste permission prompt, behaviour on macOS 14
  to 26, performance and memory with many or large images, CI.

## Release 1.0.0

Published 2026-11-28: <https://github.com/JoergBrors/mac-snip/releases/tag/v1.0.0>, tag on
commit `106081a`. Release notes: [docs/releases/v1.0.0.md](docs/releases/v1.0.0.md).

- `make release`: 82 tests (7 live checks skipped), app and DMG notarized, verdict RELEASABLE.
- `release.yml` run 46176217261 succeeded (first run); its unsigned files were removed from the release.
- `make publish` uploaded the files. The downloaded DMG matched its checksum, was stapled and accepted by Gatekeeper.
- Not included: universal or Intel build, PKG. `release-signed.yml` has never run.
- Manual checklist items are not filled in.

## Latest change: automated checklist and screenshots

- `make check`: 82 tests, 7 live checks skipped, 0 failures; 9 interface screenshots, reviewed once (the selected
  settings tab label is invisible in the offscreen rendering).
- `make check-live`, after granting Screen Recording to MacSnip Debug: first run 1 failure (check 8, a foreign
  macOS dialog covered part of the test window; the selection overlay was not in the image); second run 82 tests,
  0 failures, checklist items 6 to 12 and 21 passed.
- Live checks use coloured test windows and a simulated mouse; real menus, tooltips and third-party apps remain
  manual. A foreign window or dialog over the test area makes them fail.
- The changed CI workflow had not run when this was written.

## Default shortcut ⌃⌥W

Settings schema 3. `make test`: 68 tests, with 0 failures. The installed release app does not contain this change yet. Older sections mention ⌥Q or ⌥W.

## Separate Debug identity

Debug builds are now “MacSnip Debug” (`app.macsnip.MacSnip.debug`); `make install` asks before replacing a
Developer ID build. The stale release permission entry was reset; the user confirmed that the Screen Recording permission now
works with the installed release app. `make test`: 67 tests, 0 failures.

## Signing and release infrastructure

| Step | Actual result |
| --- | --- |
| `make doctor`, `make signing-check` | passed; Development and Developer ID Application valid, team 5QH4WD6887 |
| Developer ID Installer | not present; `make pkg` skipped (PKG path never executed) |
| `make test` | 67 tests, 0 failures |
| `make build-debug`, `make build-release` | succeeded |
| native Xcode Release with project settings | Developer ID, timestamp, no get-task-allow |
| `make sign`, `make dmg` (arm64 and universal) | succeeded with Developer ID and timestamp |
| first `make release` with credentials | DMG accepted; `syspolicy_check` failed: app inside had no ticket |
| `make release` after stapling the app first | succeeded (arm64): app and DMG accepted and stapled |
| `make verify-release` | RELEASABLE, including Gatekeeper and `syspolicy_check`; see `dist/RELEASE-REPORT.md` |
| universal DMG | signed only, **not notarized** |
| `make publish` | refused earlier (uncommitted changes); not rerun |
| installing and starting the notarized app | not done |
| CI (`build.yml`) after commit and push | first run failed in analysis (no certificate), fixed; run 46171999418 succeeded |
| `release.yml`, `release-signed.yml` | linted only at that time (see Release 1.0.0) |

Statements about releases and GitHub in older sections below are superseded.

## Release automation (earlier)

Tag-only release workflow, release documentation and ADRs added. Screen Recording permission was confirmed by the
system log and a ScreenCaptureKit capture ran; a report that ⌘V did not paste is **unresolved**. No tag has been
pushed: the release workflow has never run. Repository `JoergBrors/mac-snip` created (private at that time); CI run
46167390710 (tests, analysis, Docker checks on `xcode-27`) succeeded. Local: 67 tests, 0 failures.

## Capture frame

Glowing frame around the capture area during delayed captures; delay fixed for "Repeat last capture" with
"before selection" timing. `make test`: 67 tests, 0 failures; installed with `make install`. The frame has **not
been checked visually**, including that it is absent from the resulting image.

## Signing verification

Signing with an Apple Development certificate verified: Debug and Release have the same designated requirement
(bundle identifier and certificate, no cdhash); installed with `make install`. The script selects the identity by
fingerprint because a non-ASCII certificate name failed. `make test`: 62 tests, 0 failures. Screen Recording
permission and a real capture are still unconfirmed.

## Signing script change

Build scripts pick a local signing certificate automatically (path with a certificate **not yet verified**: none
is installed). Onboarding buttons no longer truncate (not visually verified). Screen Recording permission is
still not confirmed working: ad-hoc builds are identified by their cdhash only.

## Earlier change

VS Code debugging: Debug builds now stay in `build.noindex/`; a breakpoint was verified with command-line
`lldb`. The F5 session inside VS Code has not been tried.

## Previous change

Default shortcut is now ⌥W. Duplicate app copies were removed and `make install` was executed
(`/Applications/MacSnip.app`, ad-hoc signed). `make test`: 62 tests, 0 failures; `make validate` passed.
The DMG, universal, analyzer, UI-test, Docker and smoke-test rows below describe the earlier ⌥Q build;
those DMGs were deleted and have not been rebuilt.

## Completed in code

Global shortcut with recorder and reset; region, window, screen, all-screens and repeat capture; delay before or
after selection with cancellation; multi-display composition; clipboard modes; file output with formats,
templates and folder structures; menu bar; settings; onboarding; preview; history with thumbnails and entry
actions; launch at login; notifications; English and German; app icon; scripts, Makefile, VS Code, Docker,
Dev Container, GitHub Actions, documentation.

"Completed in code" does not mean verified on screen: see below.

## Actual results

Environment: macOS 27.2.1 arm64, Xcode 27.2, Swift 6.4.2, SDK 27.2, XcodeGen 2.49.0.

| Check | Result |
| --- | --- |
| `make bootstrap` | passed |
| `make test` | 61 tests, 0 failures (unit and integration) |
| Line coverage of the app target | 29.0 % (UI and ScreenCaptureKit code is not covered) |
| `xcodebuild analyze` | succeeded |
| Release build arm64 | succeeded, ad-hoc signed, Hardened Runtime |
| Release build universal | succeeded, `lipo` reports x86_64 and arm64; x86_64 never executed |
| arm64 and universal DMG | created, `hdiutil verify` valid |
| UI test target | compiles; **not executed** |
| `make validate`, `make docker-check` | passed |
| Launch smoke test (Release) | started, onboarding window shown, quit cleanly, no crash report |
| Idle measurement, about 17 s after launch | 0.0 % CPU, 27 MB physical footprint (99 MB RSS) |
| Developer ID signing, notarization | **not performed** (no credentials configured); `spctl` rejects the app |
| `make install` | executed after the ⌥W change |
| GitHub Actions | CI succeeded (see latest change); release workflow never run |

A test found one defect that was fixed: the saved folder path was dropped when settings were reloaded.

## Pending

- Manual column of the checklist in [docs/TESTING.md](docs/TESTING.md): not filled in.
- Performance of overlay appearance, capture latency and repeated-capture memory use: not measured.
- Annotation editor (optional): not implemented.
- Linux Swift tests (optional): not implemented.

## Known limitations

- Ad-hoc signed builds may lose the Screen Recording permission after a rebuild.
- Not sandboxed; not notarized.
- Protected content appears black; there is no dedicated detection or error message.
- Window mode lists normal-level windows only (no menus or Dock). Shadow output needs manual verification.
- MacSnip's own windows are always excluded, so it cannot capture its settings window.
- The delayed-capture frame stays where the window was selected, even if that window moves. With delay
  before selection no frame is shown, because no area is chosen yet.
- Escape cancels a countdown only if the countdown panel has keyboard focus; use ⌃⌥W or the menu.
- The selection overlay takes focus, so menus already open may close. Open them during the delay.
- Gaps between displays are transparent (black in JPEG); composed images are 8 bits per channel.
- Without a delay, capture waits 150 ms for the overlay to disappear.
- A display change is detected once per countdown tick and again before capture.
- Temporary copies for open, drag and share are removed only at the next start.
- CI and releases depend on the `xcode-27` runner image; older Xcode versions are untested.
