import AppKit

struct CaptureResult {
    let shot: CapturedImage
    let outcome: ExportOutcome
}

/// What happens with the captured image.
enum CapturePurpose: Equatable, Sendable {
    /// Clipboard and file as configured.
    case standard
    /// As standard, and the analysis is shown afterwards.
    case analyze
    /// The image is only read for its text: nothing is copied as an image, saved or recorded.
    case extractText
}

/// Callbacks into the UI layer. All are invoked on the main actor.
struct CaptureHooks {
    var stateChanged: (CaptureState) -> Void = { _ in }
    /// Remaining seconds while counting down; `nil` when the countdown UI should go away.
    var countdown: (Int?) -> Void = { _ in }
    /// Area (Quartz global coordinates) to mark while a delayed capture is pending; `nil` removes the mark.
    var highlight: (CGRect?) -> Void = { _ in }
    var finished: (CaptureResult) -> Void = { _ in }
    var analyze: (CapturedImage) -> Void = { _ in }
    var extractText: (CapturedImage) -> Void = { _ in }
    var failed: (Error) -> Void = { _ in }
    var permissionNeeded: () -> Void = {}
}

/// Orchestrates one capture at a time:
/// select (overlay) -> store target -> remove overlay -> restore focus -> countdown -> *live* capture -> export.
@MainActor
final class CaptureCoordinator {
    private enum Target {
        case region(CGRect)
        case window(WindowSelection)
    }

    private let settings: SettingsModel
    private let geometry: DisplayGeometryServicing
    private let permissions: PermissionsServicing
    private let capturer: ScreenCapturing
    private let regionSelector: RegionSelecting
    private let windowSelector: WindowSelecting
    private let countdownService: Countdowning
    private let exporter: ScreenshotExporter
    private let bookmarks: BookmarkServicing
    private let recorder: ImageRecording
    private let tickInterval: Duration
    private let settleDelay: Duration

    var hooks = CaptureHooks()
    private(set) var machine = CaptureStateMachine()
    private var task: Task<Void, Never>?
    private var displayChanged = false
    private var countdownTask: Task<Void, Error>?
    private var skipRequested = false

    /// True from `start` until the operation has been cleaned up (also before the first state change).
    var isBusy: Bool { task != nil }
    var state: CaptureState { machine.state }

    init(settings: SettingsModel, geometry: DisplayGeometryServicing, permissions: PermissionsServicing,
         capturer: ScreenCapturing, regionSelector: RegionSelecting, windowSelector: WindowSelecting,
         countdown: Countdowning = CountdownService(), exporter: ScreenshotExporter,
         bookmarks: BookmarkServicing, recorder: ImageRecording,
         tickInterval: Duration = .seconds(1), settleDelay: Duration = .milliseconds(150)) {
        self.settings = settings
        self.geometry = geometry
        self.permissions = permissions
        self.capturer = capturer
        self.regionSelector = regionSelector
        self.windowSelector = windowSelector
        self.countdownService = countdown
        self.exporter = exporter
        self.bookmarks = bookmarks
        self.recorder = recorder
        self.tickInterval = tickInterval
        self.settleDelay = settleDelay
    }

    // MARK: Public API

    /// Starts a capture unless one is already running. Returns false when busy.
    @discardableResult
    func start(mode: CaptureMode, delayOverride: Int? = nil, purpose: CapturePurpose = .standard) -> Bool {
        guard !isBusy else { return false }
        displayChanged = false
        task = Task { [weak self] in await self?.run(mode: mode, delayOverride: delayOverride, purpose: purpose) }
        return true
    }

    /// Global shortcut behaviour: cancel an active capture, otherwise start one.
    func toggle(mode: CaptureMode, delayOverride: Int? = nil, purpose: CapturePurpose = .standard) {
        if isBusy { cancel() } else { start(mode: mode, delayOverride: delayOverride, purpose: purpose) }
    }

    func cancel() {
        guard isBusy else { return }
        task?.cancel()
        regionSelector.cancel()
        windowSelector.cancel()
    }

    /// Ends a running countdown early and continues with the capture (or the selection) at once.
    func captureNow() {
        guard machine.state == .countingDown, let countdownTask else { return }
        skipRequested = true
        countdownTask.cancel()
    }

    /// Awaitable completion, used by tests.
    func waitUntilIdle() async { await task?.value }

    // MARK: Pipeline

    private func set(_ new: CaptureState) throws {
        try machine.transition(to: new)
        hooks.stateChanged(new)
    }

    /// Releases the operation *before* any result UI (possibly a modal alert) is shown.
    private func finishCycle() {
        task = nil
        hooks.countdown(nil)
        hooks.highlight(nil)
        machine.reset()
        hooks.stateChanged(.idle)
    }

    private func run(mode: CaptureMode, delayOverride: Int?, purpose: CapturePurpose) async {
        let log = LoggingService.shared
        do {
            guard permissions.refresh() == .granted else { throw CaptureError.permissionDenied }

            let s = settings.settings
            // Reading text is immediate: the screenshot delay does not apply.
            let delay = purpose == .extractText ? 0 : CaptureDelay.clamp(delayOverride ?? s.delaySeconds)
            let signature = geometry.configurationSignature()
            let previousApp = NSWorkspace.shared.frontmostApplication
            let ownPID = ProcessInfo.processInfo.processIdentifier

            if delay > 0, s.delayTiming == .beforeSelection, mode != .repeatLast {
                try await countdown(seconds: delay, signature: signature)
            }

            // 1. Resolve the target (this is where the overlay appears).
            let target = try await resolveTarget(mode: mode)

            // 2. Overlay is gone now. Give focus back so menus/tooltips can be opened in the right app.
            if let app = previousApp, app.processIdentifier != ownPID {
                NSApp?.yieldActivation(to: app) // cooperative activation (macOS 14+)
                app.activate()
            }

            // 3. Countdown AFTER selection: the screen content is captured live once it expires.
            // "Repeat last capture" has no selection step, so its delay always runs here.
            if delay > 0, s.delayTiming == .afterSelection || mode == .repeatLast {
                hooks.highlight(rect(of: target))
                try await countdown(seconds: delay, signature: signature)
                hooks.highlight(nil) // gone before the settle delay and the capture
            }
            try Task.checkCancellation()
            if geometry.configurationSignature() != signature { throw CaptureError.displayConfigurationChanged }

            // 4. Capture
            try set(.capturing)
            try? await Task.sleep(for: settleDelay) // let the compositor drop the overlay/countdown frames
            let image = try await capture(target: target, settings: s)
            try Task.checkCancellation()

            // 5. Process
            try set(.processing)
            let shot = CapturedImage(image: image, mode: mode == .repeatLast ? .region : mode,
                                     displayID: displayID(for: target), date: Date())
            // 6. Export (clipboard and file are independent)
            try set(.exporting)
            if purpose == .extractText {
                try set(.completed)
                finishCycle()
                hooks.extractText(shot)
                return
            }
            let directory = bookmarks.selectedFolder() ?? StoragePaths.defaultDirectory
            let sequence = settings.nextSequence()
            let outcome = await exporter.export(shot, settings: settings.settings, directory: directory, sequence: sequence)
            // Returns at once; storing and analysing never delay the screenshot.
            recorder.record(ImageBox(image: shot.image), source: .capture, mode: shot.mode,
                            savedURL: outcome.savedURL, date: shot.date)

            if outcome.status == .failed {
                throw outcome.saveError ?? outcome.clipboardError ?? CaptureError.captureFailed("export failed")
            }
            try set(.completed)
            finishCycle()
            hooks.finished(CaptureResult(shot: shot, outcome: outcome))
            if purpose == .analyze { hooks.analyze(shot) }
        } catch is CancellationError {
            if displayChanged { fail(CaptureError.displayConfigurationChanged) } else { cancelled() }
        } catch {
            log.error("Capture failed")
            fail(error)
        }
    }

    private func cancelled() {
        try? machine.transition(to: .cancelled)
        hooks.stateChanged(.cancelled)
        finishCycle()
    }

    private func fail(_ error: Error) {
        if machine.state != .failed { try? machine.transition(to: .failed) }
        hooks.stateChanged(.failed)
        finishCycle()
        if let e = error as? CaptureError, e == .permissionDenied { hooks.permissionNeeded() } else { hooks.failed(error) }
    }

    // MARK: Steps

    private func countdown(seconds: Int, signature: String) async throws {
        try set(.countingDown)
        skipRequested = false
        let service = countdownService, interval = tickInterval
        // A child task of its own, so that "capture now" can end the countdown without cancelling the capture.
        let running = Task { @MainActor [weak self] in
            try await service.run(seconds: seconds, tickInterval: interval) { remaining in
                guard let self else { return }
                self.hooks.countdown(remaining)
                if self.geometry.configurationSignature() != signature {
                    self.displayChanged = true
                    self.task?.cancel()
                }
            }
        }
        countdownTask = running
        defer { countdownTask = nil }
        do {
            try await withTaskCancellationHandler { try await running.value } onCancel: { running.cancel() }
        } catch is CancellationError where skipRequested && !Task.isCancelled && !displayChanged {
            // Skipped on request.
        }
        hooks.countdown(nil)
        try Task.checkCancellation()
        if displayChanged { throw CancellationError() }
    }

    private func resolveTarget(mode: CaptureMode) async throws -> Target {
        let s = settings.settings
        let displays = geometry.displays()
        switch mode {
        case .camera: // cameras are handled by the camera window, never by the screen capture pipeline
            throw CaptureError.captureFailed("camera")
        case .region:
            try set(.selectingRegion)
            guard let rect = await regionSelector.selectRegion() else { throw CancellationError() }
            try? Task.checkCancellation()
            remember(.region, rect: rect, windowID: nil, enabled: s.rememberLastRegion)
            return .region(rect)
        case .window:
            try set(.selectingWindow)
            guard let sel = await windowSelector.selectWindow() else { throw CancellationError() }
            remember(.window, rect: sel.frame, windowID: sel.windowID, enabled: s.rememberLastRegion)
            return .window(sel)
        case .screen:
            guard let d = geometry.displayUnderMouse() else { throw CaptureError.displayUnavailable }
            remember(.screen, rect: d.frame, windowID: nil, enabled: s.rememberLastRegion)
            return .region(d.frame)
        case .allScreens:
            guard let first = displays.first else { throw CaptureError.displayUnavailable }
            let union = displays.dropFirst().reduce(first.frame) { $0.union($1.frame) }
            return .region(union)
        case .repeatLast:
            guard let record = settings.lastCapture else { throw CaptureError.noLastCapture }
            if record.mode == .window, let id = record.windowID {
                return .window(WindowSelection(windowID: id, frame: record.rect))
            }
            return .region(try CompositionPlanner.validateLastRegion(record, displays: displays))
        }
    }

    private func remember(_ mode: CaptureMode, rect: CGRect, windowID: UInt32?, enabled: Bool) {
        guard enabled else { return }
        let best = geometry.displays().max { $0.frame.intersection(rect).area < $1.frame.intersection(rect).area }
        settings.lastCapture = LastCaptureRecord(mode: mode, rect: rect, displayID: best?.id ?? 0, windowID: windowID)
    }

    private func capture(target: Target, settings s: AppSettings) async throws -> CGImage {
        switch target {
        case .region(let rect):
            let plan = try CompositionPlanner.plan(selection: rect, displays: geometry.displays())
            return try await capturer.capture(plan: plan, includeCursor: s.includeCursor)
        case .window(let sel):
            return try await capturer.captureWindow(id: sel.windowID, includeCursor: s.includeCursor,
                                                    includeShadow: s.includeWindowShadow)
        }
    }

    private func rect(of target: Target) -> CGRect {
        switch target {
        case .region(let r): r
        case .window(let w): w.frame
        }
    }

    private func displayID(for target: Target) -> UInt32 {
        let rect = rect(of: target)
        return geometry.displays().max { $0.frame.intersection(rect).area < $1.frame.intersection(rect).area }?.id ?? 0
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
}
