# Architecture

Decisions and their reasons: [architecture decision records](adr/README.md). Releases: [RELEASE.md](RELEASE.md).

## Components

```mermaid
flowchart LR
  Hotkey[HotkeyService<br/>one per HotkeyAction] --> App[AppCoordinator]
  Menu[MenuBarController] --> App
  App --> Capture[CaptureCoordinator]
  Capture --> Select[Region / window selection]
  Capture --> Count[CountdownService]
  Capture --> SCK[SCKCaptureService]
  Capture --> Export[ScreenshotExporter]
  Capture --> Library[LibraryService]
  Export --> Clip[ClipboardService]
  Export --> Files[FileStorageService]
  App --> Windows[Preview, frame, countdown, analysis, history browser, settings]
  App --> Library
```

## Actions and capture purposes

`AppCoordinator.perform` maps each `HotkeyAction` (shortcut or menu entry) to a function. A capture carries a
purpose: `standard` (export), `analyze` (export, then show the analysis) or `extractText` (recognize and copy the
text only). See [ADR 0015](adr/0015-global-shortcuts-per-action.md) and
[ADR 0016](adr/0016-on-demand-actions-and-smart-search.md). `SmartSearch` is pure ranking logic over the history.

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

## Advanced analysis

```mermaid
flowchart LR
  Source[Capture, clipboard, image file] -->|ImageBox + file metadata| Service[LibraryService]
  Service --> Basic[OnDeviceImageAnalyzer]
  Basic --> Advanced[AdvancedAnalyzer: enabled features only]
  Advanced --> Vision[VisionDetectors: observed]
  Advanced --> Patterns[SensitiveDetector: observed, possible]
  Advanced --> Meta[MetadataInspector: metadata]
  Advanced --> Model[ModelInterpreter: assumption, macOS 27]
  Advanced --> Result[AdvancedAnalysis in ImageAnalysis]
  Result --> Views[Analysis window, history, search, filters, JSON]
  Patterns --> Redactor[Anonymized copy]
```

`Core/Analysis/Hardware`: `Orientation` turns the reading copy upright first and maps positions back;
`BarcodeReader`, `HardwareParser` and `InventoryExport` provide codes, inventory and CSV/JSON
([ADR 0018](adr/0018-orientation-codes-and-hardware-inventory.md)).

Code: `Core/Analysis/Advanced`. Metadata is read from the original bytes, because history copies are re-encoded.
See [ADR 0017](adr/0017-advanced-on-device-analysis.md).

## Camera

```mermaid
flowchart LR
  Window[CameraView] --> Model[CameraSessionModel]
  Model --> Provider[CameraProviding: AVCameraService]
  Provider -->|photo, else video frame| Model
  Menu[Import from iPhone/iPad] --> Import[DeviceImport]
  Model --> Handle[AppCoordinator: orientation]
  Import --> Handle
  Handle --> Export[ScreenshotExporter]
  Handle --> Library[LibraryService]
  Handle --> Analysis[Analysis window]
```

The session exists only while the camera window is open ([ADR 0019](adr/0019-camera-and-continuity-camera.md)).
The model watches connection and picture flow, reconnects and switches cameras
([ADR 0020](adr/0020-wireless-camera-resilience.md)).

```mermaid
flowchart LR
  System[AVFoundation events] --> Service[AVCameraService]
  Service --> Monitor[CameraMonitor: lists only]
  Monitor --> Menu[Menu indicator]
  Monitor --> Settings[Camera tab: status, help, diagnostics]
  Monitor --> Notify[NotificationService]
  Service --> Model[CameraSessionModel: window open]
  Model --> Notify
```

Monitor and window use separate service instances
([ADR 0021](adr/0021-camera-monitoring-and-notifications.md)).

## Scanners

```mermaid
flowchart LR
  Window[ScannerView] --> Model[ScannerSessionModel]
  Model --> Registry[ScannerRegistry: dedup, priority]
  Registry --> ICA[ImageCaptureProvider]
  Registry --> SANE[SANEProvider: scanimage process]
  Model --> Clean[DocumentProcessor: rotate, crop]
  Clean --> Library[LibraryService and analysis]
  Clean --> PDF[Searchable PDF]
```

`Core/Scanner`; see [ADR 0022](adr/0022-scanner-providers.md).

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
| `Core/Library`, `Core/Analysis` | image library, metadata files, search; Vision and language model |
| `Features` | menu bar, selection, countdown, preview, analysis, library browser, sharing, settings, about |
| `Models`, `Services` | value types; localization, logging, notifications, launch at login |

## Capture pipeline

`select → remember target → close overlay → restore focus → countdown → capture → process → export`

`CaptureStateMachine`: idle, selectingRegion, selectingWindow, countingDown, capturing, processing, exporting,
then completed, cancelled or failed, then idle. One operation at a time; a capture shortcut cancels an active one.
*Capture Now* ends only the countdown task.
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
- `HotkeyRecorder` lives in `Features/Settings`.
- The planned metadata-only history became the image library.
- Added `Scripts/common.sh`, `validate.sh` and `make-icon.swift`.
- App Sandbox is not enabled. The folder is nevertheless stored as a security-scoped bookmark.
- Localization uses `.strings` files (not a String Catalog) to support the in-app language override.
