# Architecture

Decisions and their reasons: [architecture decision records](adr/README.md). Releases: [RELEASE.md](RELEASE.md).

## Components

```mermaid
flowchart LR
  Hotkey[HotkeyService] --> App[AppCoordinator]
  Menu[MenuBarController] --> App
  App --> Capture[CaptureCoordinator]
  Capture --> Select[Region / window selection]
  Capture --> Count[CountdownService]
  Capture --> SCK[SCKCaptureService]
  Capture --> Export[ScreenshotExporter]
  Capture --> History[LibraryService]
  Export --> Clip[ClipboardService]
  Export --> Files[FileStorageService]
  App --> UI[Preview, capture frame, countdown, settings]
```

## Image library

```mermaid
flowchart LR
  Capture[CaptureCoordinator] --> Service[LibraryService]
  Clip[ClipboardMonitor] --> Service
  Service --> Meta[image.metadaten.json]
  Service --> Library[ImageLibrary: HEIC + index]
  Service --> Analyzer[OnDeviceImageAnalyzer]
  Analyzer --> Vision[Vision text and labels]
  Analyzer --> Model[System language model]
  Library --> Browser[LibraryBrowserView]
```

Recording returns immediately; analyses run one after another, with at most eight images waiting (further ones are
stored without analysis and can be analyzed in the browser). See
[ADR 0012](adr/0012-image-library-and-on-device-analysis.md).

## Delayed capture

```mermaid
sequenceDiagram
  participant U as User
  participant C as CaptureCoordinator
  participant O as Overlay
  participant S as ScreenCaptureKit
  U->>C: shortcut
  C->>O: select area
  O-->>C: rectangle (Quartz points)
  C->>U: restore focus, show frame and countdown
  U->>U: open menu or tooltip
  C->>C: remove frame, settle 150 ms
  C->>S: capture now
  S-->>C: image
  C->>U: clipboard, file, preview
```

## State machine

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> selectingRegion
  idle --> selectingWindow
  idle --> countingDown
  idle --> capturing
  selectingRegion --> countingDown
  selectingRegion --> capturing
  selectingWindow --> countingDown
  selectingWindow --> capturing
  countingDown --> selectingRegion
  countingDown --> selectingWindow
  countingDown --> capturing
  capturing --> processing
  processing --> exporting
  exporting --> completed
  completed --> idle
```

Every busy state can additionally end in `cancelled` or `failed`, which return to `idle`; `idle` can fail directly.

## Concurrency and data

UI, selection and coordination run on the main actor. Encoding and file writes run in detached tasks; the library is
an actor. Settings live in UserDefaults; images are kept only where the user saves and in the opt-in library.

## Layers

| Folder | Content |
| --- | --- |
| `App` | `MacSnipApp` (entry), `AppDelegate`, `AppCoordinator` (composition root) |
| `Core/Capture` | coordinator, state machine, ScreenCaptureKit service, countdown, composer, exporter |
| `Core/Geometry` | coordinate conversion, composition planning, display enumeration |
| `Core/Hotkeys`, `Clipboard`, `Permissions`, `Storage` | OS integrations behind protocols |
| `Features` | menu bar, selection overlays, countdown, preview, history, settings and onboarding |
| `Models`, `Services` | value types; localization, logging, notifications, launch at login |

## Capture pipeline

`select → remember target → close overlay → restore focus → countdown → capture → process → export`

`CaptureStateMachine`: idle, selectingRegion, selectingWindow, countingDown, capturing, processing, exporting,
then completed, cancelled or failed, then idle. One operation at a time; the global shortcut cancels an active one.
A display configuration change during the countdown (checked at each tick) or before capture aborts it.

## Coordinates and multi-display output

AppKit uses a bottom-left origin; Quartz and ScreenCaptureKit use a top-left origin. Selections are converted to
Quartz global points once, at the UI boundary. For each intersected display, `CompositionPlanner` produces a
pixel-aligned, display-local `sourceRect` captured at native resolution.

**Output scaling policy:** the canvas uses the highest scale factor involved; lower-density segments are upscaled.
Areas not covered by any display stay transparent (black in JPEG). The composed canvas is 8 bits per channel in
the first segment's color space. A single-display capture is passed through without recomposition.

## Deviations from the original specification

- AppKit entry point instead of a SwiftUI `App`: every window is created on demand by an agent app.
- `NSStatusItem` instead of `MenuBarExtra`, for the countdown title and dynamic menu.
- `CaptureFrameController` marks the area of delayed captures.
- `HotkeyRecorder` lives in `Features/Settings`; history and preview types live in their feature folders.
- Added `Scripts/common.sh`, `validate.sh` and `make-icon.swift`.
- App Sandbox is not enabled. The folder is nevertheless stored as a security-scoped bookmark.
- Localization uses `.strings` files (not a String Catalog) to support the in-app language override.
