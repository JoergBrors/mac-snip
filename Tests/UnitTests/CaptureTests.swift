import XCTest
@testable import MacSnip

final class StateMachineTests: XCTestCase {
    func testHappyPath() throws {
        var m = CaptureStateMachine()
        for s: CaptureState in [.selectingRegion, .countingDown, .capturing, .processing, .exporting, .completed, .idle] {
            try m.transition(to: s)
        }
    }

    func testInvalidTransition() {
        var m = CaptureStateMachine()
        XCTAssertThrowsError(try m.transition(to: .exporting))
        XCTAssertEqual(m.state, .idle)
    }

    func testBusyAndReset() throws {
        var m = CaptureStateMachine()
        try m.transition(to: .capturing)
        XCTAssertTrue(m.state.isBusy)
        m.reset()
        XCTAssertEqual(m.state, .idle)
    }
}

@MainActor
final class CaptureCoordinatorTests: XCTestCase {
    private var log: EventLog!
    private var repo: MemorySettingsRepository!
    private var settings: SettingsModel!
    private var geometry: StubGeometry!
    private var permissions: StubPermissions!
    private var capturer: MockCapturer!
    private var selector: MockRegionSelector!
    private var clipboard: MockClipboard!
    private var storage: MockStorage!
    private var recorder: MockRecorder!
    private var coordinator: CaptureCoordinator!
    private var results: [CaptureResult] = []
    private var errors: [Error] = []
    private var ticks: [Int] = []

    override func setUp() async throws {
        log = EventLog(); repo = MemorySettingsRepository(); geometry = StubGeometry()
        permissions = StubPermissions(); capturer = MockCapturer(log: log); selector = MockRegionSelector(log: log)
        clipboard = MockClipboard(); storage = MockStorage(); recorder = MockRecorder()
        results = []; errors = []; ticks = []
        settings = SettingsModel(repository: repo, bookmarks: StubBookmarks(), launchService: StubLaunch(),
                                 permissions: permissions)
        coordinator = CaptureCoordinator(
            settings: settings, geometry: geometry, permissions: permissions, capturer: capturer,
            regionSelector: selector, windowSelector: MockWindowSelector(),
            exporter: ScreenshotExporter(clipboard: clipboard, storage: storage, encoder: ImageEncodingService()),
            bookmarks: StubBookmarks(), recorder: recorder,
            tickInterval: .milliseconds(20), settleDelay: .zero)
        coordinator.hooks.finished = { [unowned self] in results.append($0) }
        coordinator.hooks.failed = { [unowned self] in errors.append($0) }
        coordinator.hooks.countdown = { [unowned self] remaining in
            if let remaining { ticks.append(remaining); log.events.append("tick\(remaining)") }
        }
    }

    private func run(_ mode: CaptureMode = .region) async {
        XCTAssertTrue(coordinator.start(mode: mode))
        await coordinator.waitUntilIdle()
    }

    func testDelayStartsAfterSelectionAndCapturesAfterwards() async {
        settings.settings.delaySeconds = 3
        await run()
        XCTAssertEqual(log.events, ["select", "tick3", "tick2", "tick1", "tick0", "capture"])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(clipboard.images, 1)
        XCTAssertEqual(coordinator.state, .idle)
    }

    func testFrameMarksSelectionOnlyWhileCountingDown() async {
        settings.settings.delaySeconds = 1
        var rects: [CGRect] = []
        coordinator.hooks.highlight = { [unowned self] rect in
            if let rect { rects.append(rect) }
            log.events.append(rect == nil ? "frameOff" : "frameOn")
        }
        await run()
        XCTAssertEqual(rects, [selector.result!])
        XCTAssertEqual(Array(log.events.prefix(6)), ["select", "frameOn", "tick1", "tick0", "frameOff", "capture"])
    }

    func testNoFrameWithoutDelay() async {
        var marked = false
        coordinator.hooks.highlight = { if $0 != nil { marked = true } }
        await run()
        XCTAssertFalse(marked)
    }

    func testFrameRemovedOnCancel() async {
        settings.settings.delaySeconds = 60
        var visible = false
        coordinator.hooks.highlight = { visible = $0 != nil }
        XCTAssertTrue(coordinator.start(mode: .region))
        while ticks.isEmpty { await Task.yield() }
        XCTAssertTrue(visible)
        let pending = Task { await coordinator.waitUntilIdle() }
        await Task.yield()
        coordinator.cancel()
        await pending.value
        XCTAssertFalse(visible)
    }

    func testRepeatLastHonoursDelayInBothTimings() async {
        await run()
        settings.settings.delaySeconds = 1
        settings.settings.delayTiming = .beforeSelection
        ticks = []
        await run(.repeatLast)
        XCTAssertEqual(ticks, [1, 0])
    }

    private func startAndWaitForCountdown() async -> Task<Void, Never> {
        XCTAssertTrue(coordinator.start(mode: .region))
        while ticks.isEmpty { await Task.yield() }
        let pending = Task { await coordinator.waitUntilIdle() }
        await Task.yield()
        return pending
    }

    func testCaptureNowSkipsTheRemainingCountdown() async {
        settings.settings.delaySeconds = 60
        var frameVisible = false
        coordinator.hooks.highlight = { frameVisible = $0 != nil }
        let pending = await startAndWaitForCountdown()
        coordinator.captureNow()
        coordinator.captureNow() // a double click has no further effect
        await pending.value
        XCTAssertEqual(log.events, ["select", "tick60", "capture"])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(capturer.plans.count, 1)
        XCTAssertFalse(frameVisible)
        XCTAssertTrue(errors.isEmpty)
        XCTAssertEqual(coordinator.state, .idle)
    }

    func testCaptureNowBeforeSelectionOpensTheSelection() async {
        settings.settings.delaySeconds = 60
        settings.settings.delayTiming = .beforeSelection
        let pending = await startAndWaitForCountdown()
        coordinator.captureNow()
        await pending.value
        XCTAssertEqual(log.events, ["tick60", "select", "capture"])
    }

    func testCancelAfterCaptureNowStillCancels() async {
        settings.settings.delaySeconds = 60
        let pending = await startAndWaitForCountdown()
        coordinator.captureNow()
        coordinator.cancel()
        await pending.value
        XCTAssertTrue(results.isEmpty)
        XCTAssertEqual(clipboard.images, 0)
    }

    func testCaptureNowWhileIdleDoesNothing() async {
        coordinator.captureNow()
        XCTAssertFalse(coordinator.isBusy)
        XCTAssertTrue(log.events.isEmpty)
    }

    func testExtractTextNeitherCopiesImageNorSavesNorRecords() async {
        settings.settings.autoSave = true
        var extracted = 0
        coordinator.hooks.extractText = { _ in extracted += 1 }
        XCTAssertTrue(coordinator.start(mode: .region, purpose: .extractText))
        await coordinator.waitUntilIdle()
        XCTAssertEqual(extracted, 1)
        XCTAssertEqual(clipboard.images, 0)
        XCTAssertTrue(storage.requests.isEmpty)
        XCTAssertTrue(recorder.records.isEmpty)
        XCTAssertTrue(results.isEmpty)
        XCTAssertEqual(coordinator.state, .idle)
    }

    func testExtractTextIgnoresTheScreenshotDelay() async {
        settings.settings.delaySeconds = 10
        for timing in DelayTiming.allCases {
            settings.settings.delayTiming = timing
            XCTAssertTrue(coordinator.start(mode: .region, purpose: .extractText))
            await coordinator.waitUntilIdle()
        }
        XCTAssertTrue(ticks.isEmpty)
    }

    func testCaptureAndAnalyzeExportsAndRequestsAnalysis() async {
        var analyzed = 0
        coordinator.hooks.analyze = { _ in analyzed += 1 }
        XCTAssertTrue(coordinator.start(mode: .region, purpose: .analyze))
        await coordinator.waitUntilIdle()
        XCTAssertEqual(analyzed, 1)
        XCTAssertEqual(clipboard.images, 1)
        await run()
        XCTAssertEqual(analyzed, 1, "a normal capture requests no analysis")
    }

    func testDelayOverrideForDelayedShortcut() async {
        XCTAssertTrue(coordinator.start(mode: .region, delayOverride: 2))
        await coordinator.waitUntilIdle()
        XCTAssertEqual(log.events, ["select", "tick2", "tick1", "tick0", "capture"])
    }

    func testDelayBeforeSelection() async {
        settings.settings.delaySeconds = 1
        settings.settings.delayTiming = .beforeSelection
        await run()
        XCTAssertEqual(log.events, ["tick1", "tick0", "select", "capture"])
    }

    func testNoOverlappingCaptures() async {
        XCTAssertTrue(coordinator.start(mode: .region))
        XCTAssertTrue(coordinator.isBusy)
        XCTAssertFalse(coordinator.start(mode: .screen))
        await coordinator.waitUntilIdle()
        XCTAssertEqual(capturer.plans.count, 1)
    }

    func testSecondShortcutPressCancelsCountdown() async {
        settings.settings.delaySeconds = 60
        coordinator.toggle(mode: .region)
        while ticks.isEmpty { await Task.yield() }
        let pending = Task { await coordinator.waitUntilIdle() }
        await Task.yield()
        coordinator.toggle(mode: .region)
        await pending.value
        XCTAssertFalse(coordinator.isBusy)
        XCTAssertFalse(log.events.contains("capture"))
        XCTAssertEqual(clipboard.images, 0)
        XCTAssertTrue(errors.isEmpty)
    }

    func testEscapeDuringSelectionLeavesClipboardUntouched() async {
        selector.result = nil
        await run()
        XCTAssertEqual(clipboard.images, 0)
        XCTAssertTrue(errors.isEmpty)
        XCTAssertEqual(coordinator.state, .idle)
    }

    func testDisplayChangeDuringCountdownAborts() async {
        settings.settings.delaySeconds = 5
        coordinator.hooks.countdown = { [unowned self] in if $0 == 4 { geometry.signature = "b" } }
        await run()
        XCTAssertEqual(errors.first as? CaptureError, .displayConfigurationChanged)
        XCTAssertFalse(log.events.contains("capture"))
    }

    func testCaptureFailureDoesNotTouchClipboard() async {
        capturer.error = .protectedContent
        await run()
        XCTAssertEqual(errors.first as? CaptureError, .protectedContent)
        XCTAssertEqual(clipboard.images, 0)
        XCTAssertFalse(coordinator.isBusy)
    }

    func testMissingPermission() async {
        permissions.state = .denied
        var asked = false
        coordinator.hooks.permissionNeeded = { asked = true }
        await run()
        XCTAssertTrue(asked)
        XCTAssertTrue(log.events.isEmpty)
    }

    func testSaveFailureStillCopies() async {
        settings.settings.autoSave = true
        storage.error = .diskFull
        await run()
        XCTAssertEqual(clipboard.images, 1)
        XCTAssertEqual(results.first?.outcome.status, .partial)
    }

    func testClipboardFailureStillSaves() async {
        settings.settings.autoSave = true
        clipboard.fail = true
        await run()
        XCTAssertNotNil(results.first?.outcome.savedURL)
        XCTAssertNotNil(results.first?.outcome.clipboardError)
        XCTAssertEqual(results.first?.outcome.status, .partial)
    }

    func testClipboardOnlyFailureReportsError() async {
        clipboard.fail = true
        await run()
        XCTAssertEqual(errors.first as? ClipboardError, .writeFailed)
    }

    func testFilePathClipboardMode() async {
        settings.settings.autoSave = true
        settings.settings.clipboardMode = .filePath
        await run()
        XCTAssertEqual(clipboard.paths.count, 1)
        XCTAssertEqual(clipboard.images, 0)
    }

    func testRepeatLastCapture() async {
        await run()
        selector.result = nil
        await run(.repeatLast)
        XCTAssertEqual(capturer.plans.count, 2)
        XCTAssertEqual(capturer.plans[0], capturer.plans[1])
    }

    func testRepeatWithoutHistoryFails() async {
        await run(.repeatLast)
        XCTAssertEqual(errors.first as? CaptureError, .noLastCapture)
    }

    func testSuccessfulCaptureIsRecordedOnce() async {
        settings.settings.autoSave = true
        await run()
        XCTAssertEqual(recorder.records.count, 1)
        XCTAssertEqual(recorder.records.first?.source, .capture)
        XCTAssertNotNil(recorder.records.first?.savedURL)
    }

    func testFailedCaptureIsNotRecorded() async {
        capturer.error = .protectedContent
        await run()
        XCTAssertTrue(recorder.records.isEmpty)
    }
}
