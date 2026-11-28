import AppKit
import XCTest
@testable import MacSnip

/// Real ScreenCaptureKit checks. Skipped unless started with `make check-live`, because they need the
/// Screen Recording permission of "MacSnip Debug" and briefly show windows on screen.
@MainActor
final class LiveCaptureChecks: XCTestCase {
    private var targets: [Process] = []

    override func setUp() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["MACSNIP_LIVE"] == "1", "live checks not requested (make check-live)")
        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess() // adds "MacSnip Debug" to the list in System Settings
            throw XCTSkip("Screen Recording not granted to MacSnip Debug")
        }
    }

    override func tearDown() async throws {
        targets.forEach { $0.terminate() }
        targets = []
    }

    // MARK: Checks

    func testCheck06And07CapturesContentShownDuringDelay() async throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let target = try showTarget(Self.area(on: screen))
        let rig = Rig(delay: 2)
        rig.onTick = { if $0 == 1 { target.send("green") } } // appears only after the selection, like a menu
        let image = try await rig.capture(Self.area(on: screen).insetBy(dx: 40, dy: 40))
        record(image, "live-06-07-content-after-delay")
        assertSolid(image, red: 0, green: 1)
    }

    func testCheck08SelectionOverlayNotInImage() async throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        _ = try showTarget(Self.area(on: screen))
        let image = try await Rig(delay: 0).capture(Self.area(on: screen).insetBy(dx: 40, dy: 40))
        record(image, "live-08-without-overlay")
        assertSolid(image, red: 1, green: 0)
    }

    func testCheck09CountdownAndFrameNotInImage() async throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        // Large area at the top centre, where the floating countdown panel appears.
        let visible = screen.visibleFrame
        let area = NSRect(x: visible.midX - 250, y: visible.maxY - 320, width: 500, height: 320)
        _ = try showTarget(area)
        let rig = Rig(delay: 2)
        var sawWindows = false
        rig.onTick = { remaining in
            if remaining == 1 { sawWindows = NSApp.windows.filter(\.isVisible).count >= 2 }
        }
        let image = try await rig.capture(area.insetBy(dx: 10, dy: 10))
        record(image, "live-09-without-countdown-and-frame")
        XCTAssertTrue(sawWindows, "countdown panel and frame should have been visible")
        assertSolid(image, red: 1, green: 0)
    }

    func testCheck10SecondaryDisplays() async throws {
        let others = Array(NSScreen.screens.dropFirst())
        try XCTSkipIf(others.isEmpty, "only one display connected")
        for (index, screen) in others.enumerated() {
            let target = try showTarget(Self.area(on: screen))
            let area = Self.area(on: screen).insetBy(dx: 40, dy: 40)
            let image = try await Rig(delay: 0).capture(area)
            record(image, "live-10-secondary-display-\(index + 1)")
            assertSolid(image, red: 1, green: 0)
            XCTAssertEqual(image.width, Int(area.width * screen.backingScaleFactor))
            target.stop()
        }
    }

    func testCheck11AcrossTwoDisplays() async throws {
        let (area, scale) = try seam()
        _ = try showTargets(spanning: area)
        let image = try await Rig(delay: 0).capture(area)
        record(image, "live-11-two-displays")
        XCTAssertEqual(image.width, Int((area.width * scale).rounded()))
        assertSolid(image, red: 1, green: 0)
    }

    func testCheck12MixedScaleFactors() async throws {
        try XCTSkipIf(Set(NSScreen.screens.map(\.backingScaleFactor)).count < 2,
                      "needs displays with different scale factors")
        let (area, scale) = try seam(mixedScale: true)
        _ = try showTargets(spanning: area)
        let image = try await Rig(delay: 0).capture(area)
        record(image, "live-12-mixed-scale")
        XCTAssertEqual(image.width, Int((area.width * scale).rounded()), "highest scale factor wins")
        assertSolid(image, red: 1, green: 0)
    }

    func testCheck21WindowCaptureWithAndWithoutShadow() async throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let target = try showTarget(Self.area(on: screen))
        try await Task.sleep(for: .milliseconds(500))
        let service = SCKCaptureService()
        let plain = try await service.captureWindow(id: target.windowID, includeCursor: false, includeShadow: false)
        let shadow = try await service.captureWindow(id: target.windowID, includeCursor: false, includeShadow: true)
        record(plain, "live-21-window-without-shadow")
        record(shadow, "live-21-window-with-shadow")
        assertColor(plain, x: plain.width / 2, y: plain.height / 2, red: 1, green: 0)
        assertColor(plain, x: 2, y: plain.height / 2, red: 1, green: 0)
        XCTAssertNotEqual(Self.pixels(plain), Self.pixels(shadow), "shadow option has no visible effect")
    }

    // MARK: Target windows

    private final class Target {
        let process: Process
        let input: FileHandle
        let windowID: CGWindowID
        init(process: Process, input: FileHandle, windowID: CGWindowID) {
            self.process = process; self.input = input; self.windowID = windowID
        }
        func send(_ command: String) { input.write(Data("\(command)\n".utf8)) }
        func stop() { send("quit") }
    }

    private static func area(on screen: NSScreen) -> NSRect {
        let v = screen.visibleFrame
        return NSRect(x: v.midX - 200, y: v.midY - 150, width: 400, height: 300)
    }

    private func showTarget(_ frame: NSRect) throws -> Target {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["MACSNIP_CHECK_TARGET"], "helper not built")
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = [frame.minX, frame.minY, frame.width, frame.height].map { "\($0)" }
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        targets.append(process)
        let line = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
        let id = try XCTUnwrap(line.split(whereSeparator: \.isWhitespace).last.flatMap { UInt32($0) }, line)
        return Target(process: process, input: input.fileHandleForWriting, windowID: id)
    }

    /// A rectangle (AppKit coordinates) straddling the border of two side-by-side displays.
    private func seam(mixedScale: Bool = false) throws -> (NSRect, CGFloat) {
        for a in NSScreen.screens {
            for b in NSScreen.screens where abs(a.frame.maxX - b.frame.minX) < 1 {
                if mixedScale && a.backingScaleFactor == b.backingScaleFactor { continue }
                let low = max(a.visibleFrame.minY, b.visibleFrame.minY)
                let high = min(a.visibleFrame.maxY, b.visibleFrame.maxY)
                if high - low < 120 { continue }
                let area = NSRect(x: a.frame.maxX - 100, y: ((low + high) / 2 - 50).rounded(), width: 200, height: 100)
                return (area, max(a.backingScaleFactor, b.backingScaleFactor))
            }
        }
        throw XCTSkip("needs two displays side by side")
    }

    /// One window per display half, because macOS may confine a window to one display.
    private func showTargets(spanning area: NSRect) throws -> [Target] {
        let half = area.width / 2
        return [try showTarget(NSRect(x: area.minX - 20, y: area.minY - 20, width: half + 20, height: area.height + 40)),
                try showTarget(NSRect(x: area.midX, y: area.minY - 20, width: half + 20, height: area.height + 40))]
    }

    // MARK: Pipeline

    /// The real selection overlay, countdown UI, coordinator and ScreenCaptureKit; the mouse is simulated.
    @MainActor private final class Rig {
        var onTick: (Int) -> Void = { _ in }
        private let coordinator: CaptureCoordinator
        private let selector: RegionSelectionController
        private let panel: CountdownPanelController
        private let frame = CaptureFrameController()
        private let geometry = DisplayGeometryService()

        init(delay: Int) {
            let repository = MemorySettingsRepository()
            repository.settings.delaySeconds = delay
            let permissions = StubPermissions()
            let settings = SettingsModel(repository: repository, bookmarks: StubBookmarks(),
                                         launchService: StubLaunch(), permissions: permissions)
            selector = RegionSelectionController(geometry: geometry) { settings.settings }
            panel = CountdownPanelController {}
            coordinator = CaptureCoordinator(
                settings: settings, geometry: geometry, permissions: permissions, capturer: SCKCaptureService(),
                regionSelector: selector, windowSelector: MockWindowSelector(),
                exporter: ScreenshotExporter(clipboard: MockClipboard(), storage: MockStorage(),
                                             encoder: ImageEncodingService()),
                bookmarks: StubBookmarks(), recorder: MockRecorder())
        }

        /// `area` in AppKit coordinates.
        func capture(_ area: NSRect) async throws -> CGImage {
            try await Task.sleep(for: .milliseconds(500)) // let the target window appear
            var result: CGImage?
            var failure: Error?
            coordinator.hooks.finished = { result = $0.shot.image }
            coordinator.hooks.failed = { failure = $0 }
            coordinator.hooks.countdown = { [unowned self] remaining in
                if let remaining, remaining > 0 { panel.update(remaining: remaining) } else { panel.hide() }
                if let remaining { onTick(remaining) }
            }
            coordinator.hooks.highlight = { [unowned self] rect in
                guard let rect else { return frame.hide() }
                frame.show(around: CoordinateConverter.quartzToAppKit(rect, primaryHeight: geometry.primaryHeight),
                           color: .systemBlue)
            }
            XCTAssertTrue(coordinator.start(mode: .region))
            for _ in 0..<100 where !NSApp.windows.contains(where: { $0 is SelectionOverlayWindow && $0.isVisible }) {
                try await Task.sleep(for: .milliseconds(20))
            }
            selector.overlayMouseDown(at: area.origin)
            selector.overlayMouseDragged(to: NSPoint(x: area.maxX, y: area.maxY))
            selector.overlayMouseUp(at: NSPoint(x: area.maxX, y: area.maxY))
            await coordinator.waitUntilIdle()
            if let failure { throw failure }
            return try XCTUnwrap(result)
        }
    }

    // MARK: Pixels

    private static func pixels(_ image: CGImage) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return data
    }

    /// Samples a grid including the outermost pixel rows and columns.
    private func assertSolid(_ image: CGImage, red: Double, green: Double,
                             file: StaticString = #filePath, line: UInt = #line) {
        let data = Self.pixels(image)
        var wrong = 0
        for i in 0...20 {
            for j in 0...20 {
                let x = (image.width - 1) * i / 20, y = (image.height - 1) * j / 20
                let p = (y * image.width + x) * 4
                if abs(Double(data[p]) / 255 - red) > 0.08 || abs(Double(data[p + 1]) / 255 - green) > 0.08
                    || Double(data[p + 2]) / 255 > 0.08 { wrong += 1 }
            }
        }
        XCTAssertEqual(wrong, 0, "\(wrong) of 441 samples differ from the target colour", file: file, line: line)
    }

    private func assertColor(_ image: CGImage, x: Int, y: Int, red: Double, green: Double,
                             file: StaticString = #filePath, line: UInt = #line) {
        let data = Self.pixels(image), p = (y * image.width + x) * 4
        XCTAssertEqual(Double(data[p]) / 255, red, accuracy: 0.08, file: file, line: line)
        XCTAssertEqual(Double(data[p + 1]) / 255, green, accuracy: 0.08, file: file, line: line)
    }
}
