# Testing

`make test` runs unit and integration tests. They use mocks or private resources and need no Screen Recording
permission. `make uitest` runs the GUI launch test on a logged-in Mac (not part of CI).
Current results are recorded in [IMPLEMENTATION_STATUS.md](../IMPLEMENTATION_STATUS.md).

## Manual checks for the shortcuts

Press each of ⌃⌥W, E, R, A, T, D, H, F, O, I, V in another application and confirm the function
(table in the [user guide](USER-GUIDE.md#shortcuts)); change one, disable one, and provoke a conflict.

## Camera: tests with real devices

Automated tests (`CameraTests`) use a mock camera and generated images; they never open a camera. The following need
hardware and a person. Results so far (2026-11-29, Mac17,14, macOS 27.2.1; iPhone model and iOS version not recorded):

- iPhone at first listed neither by QuickTime Player, `system_profiler` nor a discovery probe; later the probe listed
  it as Continuity Camera and Desk View while the USB tree showed no iPhone (wireless). What changed is unknown. This
  covers discovery only, not preview or capture in MacSnip.
- A capture in the debug build crashed (exception in `capturePhoto`, camera not recorded). Fixed afterwards; the fix
  is **not yet confirmed** with a camera.

| # | Check | Result |
| --- | --- | --- |
| C1 | First ⌃⌥K asks for camera access; denying shows the settings hint | open |
| C2 | iPhone appears wirelessly and by cable; disconnecting switches cameras; reconnecting is detected | open |
| C3 | Preview and picture orientation with the iPhone upright and sideways | open |
| C4 | Still picture reaches the shown size; clipboard, file, history and analysis | open |
| C5 | Built-in and USB camera, including the video-frame fallback | open |
| C6 | Delayed capture and cancel; batch mode and inventory export | open |
| C7 | *Take Photo* and *Scan Documents* from iPhone and iPad (menu appears, multi-page scan) | open |
| C8 | Live reading of a label with barcode and QR code | open |
| C9 | Camera indicator goes off when the window closes or MacSnip quits | open |
| C10 | The notarized release build can use the camera | open |
| C11 | Wireless: appears without cable | observed in a discovery probe only |
| C12 | Wireless: call, unlock, pause button show *interrupted* and recover | open |
| C13 | Wireless: out of range, switch to another camera, return | open |
| C14 | Wireless: immediate and delayed capture, ⌃⌥K, automatic analysis | open |
| C15 | Menu indicator follows connecting and disconnecting, without camera light | open |
| C16 | Notification permission, connect, disconnect, interruption; none while the camera window is active | open |
| C17 | Preferred camera survives a restart; reconnection off and on | open |
| C18 | Diagnostics and *Refresh camera list* with iPhone, built-in and USB cameras | open |

## User confirmation

2026-11-29: before approving the 1.8.0 publication the user reported that everything works so far. Which checks that
covers was not recorded, so the open entries below stay open.

## Scanners: real hardware

Automated tests (`ScannerTests`) use mock providers and processes. `LiveScannerChecks` runs only with
`build.noindex/scanner-live.txt`.

Results 2026-11-29, Samsung M267x/287x over the network, sane-backends 1.4.0:

- Discovery and capabilities through `SANEProvider` with a manual `xerox_mfp` entry: **passed** (75–600 dpi; Lineart,
  Halftone, Gray, Color; Flatbed, ADF, Auto; 216 × 297 mm). One earlier run listed no device; cause not established
  (local network permission is suspected). The same query from a shell succeeded.
- ImageCaptureCore command line probe: no scanner listed (not tried inside the app).

The scan area is read for every source: this scanner reports 297 mm for Flatbed and 355.6 mm for ADF. *Auto* reported 355.6 mm while a sheet lay in the feeder and 297 mm later; what it depends on is not
established.
*Automatic* paper limits the feeder to the regional paper length.

Found 2026-11-29: after the three-sheet scan `ProcessRunner` waited forever in `waitUntilExit()` although
`scanimage` had ended (stack sample). It now waits for the termination handler; covered by a test with 400 processes.
The fix has not been repeated with a real scan.

| # | Check | Result |
| --- | --- | --- |
| S1 | Real flatbed scan and preview, image correct | transfer passed: 150 dpi color, 1275 × 1784 px, 63 s, 57 progress reports; content not confirmed, preview open |
| S2 | Multi-page scan from the feeder, empty feeder | three sheets passed with *Automatic* paper: 3 pages in 201 s, 1275 × 1783 px (about 302 mm instead of 362 mm), 151/90/55 text lines, 3-page PDF; the app did not return afterwards in the test run (fixed, see below); empty feeder open. Earlier: one sheet passed (batch mode ended correctly): 150 dpi color, 1275 × 2135 px, 74 s; image upright and legible; whole feeder area leaves an empty strip below an A4 sheet; several sheets and empty feeder open |
| S3 | Cancel during a scan; scanner usable afterwards | open |
| S4 | Resolutions, color modes, paper sizes | open |
| S5 | Searchable PDF of a real document, rotation, crop | search passed on a printed letter (57 lines, 2247 characters, sample words found); rotated sheets and crop open |
| S6 | An ImageCaptureCore scanner (USB or AirScan), duplex | open, no device |
| S7 | Local network prompt in the notarized app | open |

## Checklist

| Command | Runs | Needs |
| --- | --- | --- |
| `make check` | all tests, mapped to the checklist; also in CI | a logged-in session |
| `make check-live` | additionally real captures with overlay, countdown and ScreenCaptureKit | Apple Development certificate; Screen Recording for **MacSnip Debug** |

Screenshots are saved to `build.noindex/screenshots/`, embedded in the report and attached to the Xcode result
bundle; CI uploads them as the artifact *checklist*. Interface images (overlay, frame, countdown, preview,
onboarding, settings, history browser, analysis, about) are rendered from MacSnip's own views, so they need no permission, contain no screen content
and do not reproduce materials or window chrome. `live-…` images are real captures of the test windows.

Both write `build.noindex/CHECKLIST-REPORT.md`; add `UPDATE_DOC=1` to update the table below. The *Manual result*
column is yours and is preserved. On the first `make check-live`, enable *MacSnip Debug* under Screen Recording and
run it again. Live checks show coloured windows for a few seconds: do not use the Mac meanwhile. Close dialogs and notifications
first: anything covering a test window makes the check fail.

On CI virtual machines the real text recognition and Apple Intelligence tests are skipped when the models are
unavailable; they are verified on a developer Mac.

Coverage: **full** – automated; **live** – real capture with `make check-live`; **partial** – the logic is
automated, interaction with the app or third-party software is not; **simulated** – the system event is faked;
**manual** – not automated. A pass never replaces the step in *Still by hand*. Third-party apps are not automated
because that would require Accessibility permission to control them.

<!-- checklist:begin -->
Last automated run: 2026-11-28, commit `152e686` with local changes.

| # | Check | Coverage | Automated result | Still by hand | Manual result |
| --- | --- | --- | --- | --- | --- |
| 1 | Capture shortcut while Safari is active | partial | passed | press the shortcut in Safari | not run |
| 2 | Capture shortcut while VS Code is active | partial | passed | press the shortcut in VS Code | not run |
| 3 | Capture shortcut while Microsoft Teams is active | partial | passed | press the shortcut in Teams | not run |
| 4 | Paste into Microsoft Word | partial | passed | paste in Word | not run |
| 5 | Paste into Microsoft Outlook | partial | passed | paste in Outlook | not run |
| 6 | Context menu with 5 s delay | live | logic passed, real check skipped (live checks not requested (make check-live)) | open a real context menu | not run |
| 7 | Tooltip with 3 s delay | live | logic passed, real check skipped (live checks not requested (make check-live)) | show a real tooltip | not run |
| 8 | Selection overlay absent from image | live | skipped (live checks not requested (make check-live)) | – | not run |
| 9 | Countdown panel and frame absent from image | live | skipped (live checks not requested (make check-live)) | – | not run |
| 10 | Capture on external monitor | live | logic passed, real check skipped (live checks not requested (make check-live)) | – | not run |
| 11 | Capture across two monitors | live | logic passed, real check skipped (live checks not requested (make check-live)) | – | not run |
| 12 | Retina plus non-Retina displays | live | logic passed, real check skipped (live checks not requested (make check-live)) | – | not run |
| 13 | Escape cancels selection | full | passed | – | not run |
| 14 | Cancel during countdown (menu and shortcut) | partial | passed | click the menu entry | not run |
| 15 | Change screenshot folder | partial | passed | use the folder dialog | not run |
| 16 | Settings persist after restart | partial | passed | restart the app | not run |
| 17 | Disconnect target monitor during countdown | simulated | passed | unplug a monitor | not run |
| 18 | Revoke Screen Recording permission | simulated | passed | revoke it in System Settings | not run |
| 19 | Disconnect storage drive | full | passed | – | not run |
| 20 | Launch at login | manual | manual only | enable it, log out and in | not run |
| 21 | Window capture with and without shadow | live | skipped (live checks not requested (make check-live)) | judge the appearance | not run |
| 22 | Paste into Slack, a browser and Preview | partial | passed | paste in each app | not run |
<!-- checklist:end -->
