# MacSnip

A lightweight, native macOS screenshot tool for the menu bar. Press **⌃⌥W**, drag a region, paste with **⌘V**.

- **On-device AI:** Apple Intelligence describes, structures and makes your screenshots searchable
  ([details](#ai-features-on-your-mac))
- Region, window, screen, all-screens and repeat-last capture (ScreenCaptureKit)
- Delayed capture (0–60 s) that starts after the selection, so menus and tooltips can be captured
- Clipboard and file output (PNG, JPEG, TIFF, HEIC) configured independently
- Optional image history, also for clipboard images, with on-device descriptions (Vision, Apple Intelligence),
  a browser and at most 5 % disk use; one `.metadaten.json` per saved image
- Optional preview thumbnail, launch at login
- English and German; no network access, telemetry or third-party dependencies

Requirements: macOS 14 or newer. Built for Apple Silicon; a Universal Binary is optional.

## AI features on your Mac

Turn on the image history (*Settings → History*) and MacSnip turns screenshots into a searchable archive:

- **Describes** the picture itself: what kind of image it is, layout, objects and highlights.
- **Structures** it: title, summary, category, keywords and key facts.
- **Reads** it: recognized text, links, e-mail addresses, phone numbers, dates and barcodes.
- **Finds** it again: a browser with full-text search and filters, for captures and, optionally, clipboard images.
- **Passes it on:** one `.metadaten.json` per saved image; share with description or text, with embedded metadata
  or as a ZIP package.

Everything runs **on your Mac** (Vision and Apple's on-device language model; no cloud, no Private Cloud Compute,
no telemetry). The history is off by default and never uses more than 5 % of the disk.

| macOS | What you get |
| --- | --- |
| 14 – 15 | text recognition, classification and extracted data |
| 26 | additionally titles, summaries and facts from the recognized text |
| 27 | additionally descriptions of the picture itself |

Apple Intelligence rows need a supported Mac with Apple Intelligence enabled. AI output can be wrong. Image
description has been tested on macOS 27; behaviour on older versions has not been verified.

## Download

With Homebrew ([details](docs/HOMEBREW.md)):

```bash
brew tap joergbrors/tap
brew trust --cask joergbrors/tap/macsnip
brew install --cask joergbrors/tap/macsnip
```

Notarized builds for Apple silicon are on the [Releases page](https://github.com/JoergBrors/mac-snip/releases).
Installation: [release notes](docs/releases/v1.2.0.md).

## Build, install, launch

```bash
brew install xcodegen        # once; full Xcode is also required
make bootstrap               # check the environment
make test                    # unit and integration tests
make install                 # Release build, installed into /Applications (or ~/Applications)
open /Applications/MacSnip.app
```

On first launch, grant **Screen Recording** permission, then quit and reopen MacSnip.

| Command | Result |
| --- | --- |
| `make generate` | generate `MacSnip.xcodeproj` |
| `make build` / `make run` | Debug build in `build.noindex/` / build and launch |
| `make release` | Release build `dist/MacSnip.app` |
| `make doctor` / `make signing-check` | check environment / certificates |
| `make sign` / `make dmg` / `make pkg` | Developer ID signature / DMG / optional PKG |
| `make notarize` / `make verify-release` | notarize and staple / verify and report |
| `make release` / `make publish` | complete local release / upload as GitHub draft after approval |
| `make validate` / `make docker-check` | repository checks, native or in Docker |
| `make clean` | remove build output |

## Signing

Local builds use your Apple Development certificate (or `MacSnip Local`, or ad-hoc). Distribution uses Developer
ID and notarization: see [Signing](docs/SIGNING.md), [Notarization](docs/NOTARIZATION.md) and
[Releases](docs/RELEASE.md).

## Documentation

[User guide](docs/USER-GUIDE.md) · [Architecture](docs/ARCHITECTURE.md) · [Development](docs/DEVELOPMENT.md) ·
[Testing](docs/TESTING.md) · [Permissions](docs/PERMISSIONS.md) · [Security](docs/SECURITY.md) ·
[Releases](docs/RELEASE.md) · [Homebrew](docs/HOMEBREW.md) · [Decisions (ADR)](docs/adr/README.md) ·
[Status and known limitations](IMPLEMENTATION_STATUS.md)

MIT License.
