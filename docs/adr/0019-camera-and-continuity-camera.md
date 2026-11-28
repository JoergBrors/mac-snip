# ADR 0019: Camera and Continuity Camera

Status: accepted (2026-11-29)

## Context

Labels, documents and hardware should be photographed with an iPhone, a built-in or a USB camera and processed like
screen captures, on the device, without an iOS companion app, on macOS 14 or newer.

## Decision

- **Discovery:** one `AVCaptureDevice.DiscoverySession` for `continuityCamera`, `deskViewCamera`,
  `builtInWideAngleCamera` and `external`; its key-value observable `devices` reports connections.
  `NSCameraUseContinuityCameraDeviceType` is set. The chosen camera is remembered; otherwise iPhone, built-in,
  external.
- **Seam:** `CameraProviding` (implemented by `AVCameraService`, mocked in tests); `CameraSessionModel` owns the state
  and is composed by `AppCoordinator`. Camera pictures do not pass `CaptureCoordinator`: it and its state machine stay
  responsible for screen captures only. `CaptureMode.camera` is only a label and never a default mode.
- **Still images:** `AVCapturePhotoOutput` at the largest size the active format reports, quality prioritized. If it
  is missing, fails or does not answer within 8 s, the latest video frame is used. The rotation angle comes from
  `AVCaptureDevice.RotationCoordinator`; the existing text-based orientation detection follows.
- **Rejected settings:** AVFoundation raises Objective-C exceptions for settings it does not accept. Photo
  dimensions are taken from the format that is active after the session started, settings never exceed what the output
  allows, and a small Objective-C function (`MacSnipCatchException`, the only Objective-C code) turns an exception
  into the video-frame fallback. Only the framework's message is logged.
- **Pipeline:** orientation, `ScreenshotExporter` (clipboard, file), `LibraryService` (history, metadata file),
  preview and the analysis window with anonymization and export. Batch mode does not touch the clipboard, collects
  the pictures and exports their inventory together.
- **Delay:** counts down in the camera window; the picture is taken afterwards. A second trigger cancels.
- **Import from iPhone and iPad:** AppKit's system menu item (`NSMenuItem.importFromDeviceIdentifier`) with
  `NSServicesMenuRequestor`. macOS performs capture and document scanning; scanned PDFs are rendered to images
  (at most 50 pages, 200 dpi, longest edge 4000 px).
- **Live reading:** optional text and code recognition on one frame per second; nothing is stored.
- **Shortcut:** ⌃⌥K opens the camera window; while it is open it takes the picture.
- **Permission:** requested when the window is opened. Entitlement `com.apple.security.device.camera` for the
  Hardened Runtime; the release checks allow exactly this one. Closing the window removes all inputs and outputs.

## Consequences

- MacSnip now holds a camera permission and one entitlement.
- Behavior with a real iPhone depends on Apple's requirements and cannot be covered by automated tests.
