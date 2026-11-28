# Changelog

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
