# Changelog

## 1.9.0 – 2026-12-01

Release notes: [docs/releases/v1.9.0.md](docs/releases/v1.9.0.md).

### Added

- Extracted text can be translated on request with Apple Intelligence on the Mac (macOS 26+, ADR 0023).

## 1.8.0 – 2026-11-29

Release notes: [docs/releases/v1.8.0.md](docs/releases/v1.8.0.md). First publication of 1.4.0 to 1.7.0 as well.

### Added

- Scanner window (⌃⌥J) with ImageCaptureCore and optional SANE providers, device capabilities, preview, progress,
  cancellation, feeder scanning, manual SANE device, rotation, crop, searchable PDF, history and analysis.

### Changed

- MacSnip may use the local network for scanners.

## 1.7.0 – 2026-11-29

Release notes: [docs/releases/v1.7.0.md](docs/releases/v1.7.0.md). First publication of 1.4.0 to 1.6.0 as well.

### Added

- Camera availability in the menu, camera settings tab, optional notifications, preferred camera, refresh,
  troubleshooting hints and diagnostics.

### Changed

- Event-driven monitoring; the check for a silent camera runs every 2 s only while the window is open and restarts
  at most three times.

## 1.6.0 – 2026-11-29

Release notes: [docs/releases/v1.6.0.md](docs/releases/v1.6.0.md). First publication of 1.4.0 and 1.5.0 as well.

### Added

- Camera window (⌃⌥K) for iPhone (Continuity Camera), built-in and USB cameras: live preview, connection
  monitoring, still capture with video-frame fallback, delay, batch mode, optional live text and code reading.
- Import of photos and document scans from iPhone and iPad.
- Wireless use: interruption display, automatic reconnection, camera switching and return to the iPhone.
- Camera pictures use clipboard, files, history, analysis, inventory export and anonymization.

### Changed

- MacSnip asks for camera access when the camera window is opened; new entitlement
  `com.apple.security.device.camera`.

## 1.5.0 – 2026-11-29

Release notes: [docs/releases/v1.5.0.md](docs/releases/v1.5.0.md). Includes everything listed under 1.4.0, which was
not published.

### Added

- Automatic orientation detection; sideways and upside-down text and labels are read.
- Barcode and QR code decoding with checksum verification and GS1 identifiers.
- Hardware inventory (maker, product, model, part and serial numbers, GTIN, MAC, IMEI, specifications), product
  recognition, history filters and search, JSON and CSV export.
- Anonymization of device identifiers and codes. Metadata file schema 3.

### Fixed

- Crash when classifying object crops of images loaded from PNG or TIFF data (never published).

## 1.4.0 – not published

### Added

- Eleven global shortcuts, each changeable or disabled under *Settings → Shortcuts*.
- Text extraction from the screen, capture with immediate analysis, analysis of the clipboard image.
- Ranked smart search in the image history with similar words and today/yesterday.
- Advanced on-device analysis with provenance: objects, scenes, file metadata, privacy findings, and on macOS 27
  guesses about landmarks, logos, places and context in German and English; per-feature switches.
- Anonymized copies, analysis of image files, history filters by feature. Metadata file schema 2.

### Changed

- The shortcut setting moved from *Capture* to the new *Shortcuts* tab. Documentation and ADRs updated.

## 1.3.0 – 2026-11-28

Release notes: [docs/releases/v1.3.0.md](docs/releases/v1.3.0.md).

### Added

- *Capture Now* button in the countdown window.
- The countdown window avoids the capture area, can be dragged and keeps its position.
- Pushing a version tag releases automatically and updates the Homebrew tap.

## 1.2.0 – 2026-11-28

Release notes: [docs/releases/v1.2.0.md](docs/releases/v1.2.0.md).

### Added

- About window with author, version and project link.
- A hidden little game.

## 1.1.0 – 2026-11-28

Release notes: [docs/releases/v1.1.0.md](docs/releases/v1.1.0.md).

### Added

- Opt-in image history for screenshots and clipboard images, stored compressed, limited by count, age and size (at
  most 5 % of the disk).
- On-device description and structuring with Vision and Apple Intelligence.
- Image history browser with search and filters.
- One `.metadaten.json` file per saved image, including a description of the picture.
- Sharing from the preview and the browser, optionally with description or recognized text, with embedded
  metadata or as a ZIP package; the preview thumbnail can be dragged into other apps.

### Fixed

- The preview and the floating countdown were hidden because MacSnip was not the active app (also in 1.0.0).

### Changed

- The metadata-only history was replaced by the image history; it has to be enabled again.

## 1.0.0 – 2026-11-28

First release. Release notes: [docs/releases/v1.0.0.md](docs/releases/v1.0.0.md).

### Added

- Region, window, screen, all-screens and repeat capture with ScreenCaptureKit; multiple displays.
- Delayed capture with cancellation and a glowing frame around the chosen area.
- Global shortcut ⌃⌥W (configurable), clipboard and file output, preview, history, launch at login.
- English and German localization.
- Developer ID signing, notarization, DMG and optional PKG packaging, release verification.
- Automated checklist with screenshots (`make check`, `make check-live`).

Changes made during development (former default shortcuts ⌥Q and ⌥W, separate Debug identity) are recorded in the
[architecture decision records](docs/adr/README.md).
