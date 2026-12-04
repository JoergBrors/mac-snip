# MacSnip

**Capture anything. Find everything. Keep it private.**

MacSnip is a free, open-source, native macOS menu bar app that turns screenshots, photos and scans into searchable information. Capture a region, extract text, find previous images and, on supported Macs, use Apple Intelligence to generate descriptions and structured metadata locally.

[Download for Apple Silicon](https://github.com/JoergBrors/mac-snip/releases/latest) · [Install with Homebrew](#download) · [User guide](docs/USER-GUIDE.md) · [Report an issue](https://github.com/JoergBrors/mac-snip/issues/new)

**Built for:** IT professionals, developers, support teams and anyone who regularly captures information on a Mac.

## Why MacSnip?

- Capture once, find it again: optional searchable image history and OCR.
- Keep image analysis local: no cloud AI service or telemetry required.
- Work beyond screenshots: camera and scanner input, structured metadata and hardware label extraction.
- Use a native macOS workflow: customizable shortcuts, clipboard and file output.

Requires macOS 14 or newer; published builds target Apple Silicon. Advanced AI features depend on the macOS version and Apple Intelligence availability. Camera and scanner compatibility varies; see [known limitations](IMPLEMENTATION_STATUS.md).

If MacSnip is useful to you, consider starring the repository or sharing feedback.

## Features

A lightweight, native macOS screenshot tool for the menu bar. Press **⌃⌥W**, drag a region, paste with **⌘V**.

- **On-device AI:** Apple Intelligence describes, structures and makes your screenshots searchable
  ([details](#ai-features-on-your-mac))
- Region, window, screen, all-screens and repeat-last capture (ScreenCaptureKit)
- Delayed capture (0–60 s) that starts after the selection, so menus and tooltips can be captured
- Clipboard and file output (PNG, JPEG, TIFF, HEIC) configured independently
- Optional image history, also for clipboard images, with on-device descriptions (Vision, Apple Intelligence),
  a browser and at most 5 % disk use; one `.metadaten.json` per saved image
- Text extraction from the screen, instant analysis and a smart search of the image history
- Customizable global shortcuts ([overview](#shortcuts))
- Optional preview thumbnail, launch at login
- English and German; local image analysis without cloud AI or telemetry (optional network-connected devices may require local network access)

Requirements: macOS 14 or newer. Built for Apple Silicon; a Universal Binary is optional.

## Shortcuts

| Shortcut | Function |
| --- | --- |
| ⌃⌥W | capture region |
| ⌃⌥E | capture window |
| ⌃⌥R | capture screen |
| ⌃⌥A | capture all screens |
| ⌃⌥T | delayed capture |
| ⌃⌥D | repeat last capture |
| ⌃⌥H | open image history |
| ⌃⌥F | smart image search |
| ⌃⌥O | extract text from the screen, with optional on-device translation |
| ⌃⌥I | capture and analyze |
| ⌃⌥V | analyze clipboard image |
| ⌃⌥K | camera (iPhone, built-in, USB) |
| ⌃⌥J | scanner |

Change or disable them under *Settings → Shortcuts*. VoiceOver and some window managers use ⌃⌥ too.

## AI features on your Mac

Turn on the image history (*Settings → History*) and MacSnip turns screenshots into a searchable archive:

- **Describes** the picture itself: what kind of image it is, layout, objects and highlights.
- **Structures** it: title, summary, category, keywords and key facts.
- **Reads** it: recognized text, links, e-mail addresses, phone numbers, dates and barcodes.
- **Finds** it again: a browser with ranked search that also matches similar words, and filters.
- **On request** (without the history): extract text, analyze a new capture, the clipboard image or an image file.
- **Looks closer:** objects and their positions, scenes, file metadata, faces and sensitive details with an
  anonymized copy; on macOS 27 also guesses about landmarks, logos, places and context.
- **Reads labels:** turns sideways pictures, decodes barcodes and QR codes and builds a hardware inventory (serial,
  model and part numbers, MAC, GTIN, specifications) with CSV and JSON export.
- **Says how it knows:** every statement is marked *observed*, *decoded from code*, *from metadata* or
  *AI assumption*.
- **Passes it on:** one `.metadaten.json` per saved image; share with description or text, with embedded metadata
  or as a ZIP package.

Everything runs **on your Mac** (Vision and Apple's on-device language model; no cloud, no Private Cloud Compute,
no telemetry). The history is off by default and never uses more than 5 % of the disk.

| macOS | What you get |
| --- | --- |
| 14 – 15 | text recognition, objects, scenes, file metadata, privacy detection and anonymization |
| 26 | additionally titles, summaries and facts from the recognized text |
| 27 | additionally picture descriptions, German and English, and guesses about landmarks, logos, places, context |

Apple Intelligence rows need a supported Mac with Apple Intelligence enabled. AI output can be wrong. Image
description has been tested on macOS 27; behaviour on older versions has not been verified.

## Camera and iPhone

Live preview of iPhone (Continuity Camera), built-in and USB cameras, still capture with delay and batch mode, optional
live text and code reading, availability in the menu, optional notifications, troubleshooting help and diagnostics,
and *Import from iPhone/iPad* for photos and document scans. Pictures run through the same
on-device pipeline as screenshots. The camera is on only while its window is open. See the
[user guide](docs/USER-GUIDE.md#camera-and-iphone).

## Scanners

Scan from scanners macOS supports (ImageCaptureCore) or, optionally, through an installed SANE
(`brew install sane-backends`): capabilities read from the device, preview, flatbed and document feeder, automatic
rotation, optional crop, and searchable PDF. Pages go into the history and on-device analysis. Compatibility is not
guaranteed; see the [user guide](docs/USER-GUIDE.md#scanning).

## Download

With Homebrew ([details](docs/HOMEBREW.md)):

```bash
brew tap joergbrors/tap
brew trust --cask joergbrors/tap/macsnip
brew install --cask joergbrors/tap/macsnip
```

Notarized builds for Apple silicon are on the [Releases page](https://github.com/JoergBrors/mac-snip/releases).
Installation: [release notes](docs/releases/v1.9.0.md).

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
| `make build-release` | locally signed Release build `dist/MacSnip.app` |
| `make doctor` / `make signing-check` | check environment / certificates |
| `make sign` / `make dmg` / `make pkg` | Developer ID signature / DMG / optional PKG |
| `make notarize` / `make verify-release` | notarize and staple / verify and report |
| `make release` / `make publish` | complete local release / upload to a GitHub draft |
| `make check` / `make check-live` | test checklist / with real captures |
| `make homebrew-check` | verify the published release and the tap |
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

## Project promotion

[Press kit](marketing/PRESS-KIT.md) · [Product descriptions](marketing/PRODUCT-DESCRIPTION.md) · [Marketing resources](marketing/README.md)
