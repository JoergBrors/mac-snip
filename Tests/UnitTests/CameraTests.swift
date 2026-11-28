import CoreMedia
import XCTest
@testable import MacSnip

final class MockCamera: CameraProviding, @unchecked Sendable {
    var status = CameraAuthorization.authorized
    var grant = true
    var list: [CameraDevice] = [CameraDevice(id: "usb", name: "USB", kind: .external)]
    var capabilities = CameraCapabilities(photoSize: CGSize(width: 4000, height: 3000),
                                          videoSize: CGSize(width: 1920, height: 1080))
    var photo: Data?
    var frame: CGImage? = makeImage()
    var startFails = false
    var failingStarts = 0
    var delivering = true
    private(set) var requests = 0, stops = 0, photos = 0
    private(set) var started: [String] = []
    private(set) var handler: (@Sendable (CameraEvent) -> Void)?
    private(set) var rescans = 0

    func authorization() -> CameraAuthorization { status }
    func requestAccess() async -> Bool { requests += 1; return grant }
    func devices() -> [CameraDevice] { list }
    func observeDevices(_ handler: @escaping @Sendable (CameraEvent) -> Void) { self.handler = handler }
    func rescan() { rescans += 1 }
    func diagnostics() -> [CameraDiagnostics] { [] }
    func stopObserving() { handler = nil }
    func start(deviceID: String) async throws -> CameraCapabilities {
        if startFails { throw CameraError.cannotConfigure }
        if failingStarts > 0 { failingStarts -= 1; throw CameraError.cannotConfigure }
        started.append(deviceID)
        return capabilities
    }
    func capturePhoto() async throws -> Data {
        photos += 1
        guard let photo else { throw CameraError.noImage }
        return photo
    }
    func latestFrame() async -> CGImage? { frame }
    func isDelivering() async -> Bool { delivering }
    func stop() async { stops += 1 }
}

private func makeImage(width: Int = 40, height: Int = 20) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 0.5, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

@MainActor
final class CameraTests: XCTestCase {
    private func make(_ camera: MockCamera, remembered: String? = nil) -> CameraSessionModel {
        CameraSessionModel(provider: camera, tick: .milliseconds(5), healthInterval: .seconds(600),
                           retryDelay: .milliseconds(1), remembered: { remembered })
    }

    private func wait(_ condition: () -> Bool) async {
        for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(condition())
    }

    func testNothingIsActivatedBeforeTheWindowOpens() {
        let camera = MockCamera()
        camera.status = .notDetermined
        let model = make(camera)
        model.trigger()
        XCTAssertEqual(model.state, .closed)
        XCTAssertEqual(camera.requests, 0)
        XCTAssertTrue(camera.started.isEmpty)
    }

    func testPermissionIsRequestedOnOpenAndDenialStartsNothing() async {
        let camera = MockCamera()
        camera.status = .notDetermined
        camera.grant = false
        let model = make(camera)
        await model.open()
        XCTAssertEqual(camera.requests, 1)
        XCTAssertEqual(model.state, .permissionDenied)
        XCTAssertTrue(camera.started.isEmpty)
    }

    func testDeniedPermissionIsNotRequestedAgain() async {
        let camera = MockCamera()
        camera.status = .denied
        let model = make(camera)
        await model.open()
        XCTAssertEqual(camera.requests, 0)
        XCTAssertEqual(model.state, .permissionDenied)
    }

    func testObjectiveCExceptionIsCaughtInsteadOfCrashing() {
        let reason = MacSnipCatchException {
            NSException(name: .invalidArgumentException, reason: "bad settings", userInfo: nil).raise()
        }
        XCTAssertEqual(reason, "NSInvalidArgumentException: bad settings")
        XCTAssertNil(MacSnipCatchException {})
    }

    func testLargestPhotoSize() {
        let sizes = [CMVideoDimensions(width: 1920, height: 1080), CMVideoDimensions(width: 4032, height: 3024),
                     CMVideoDimensions(width: 0, height: 0)]
        XCTAssertEqual(CameraSelection.largest(sizes)?.width, 4032)
        XCTAssertNil(CameraSelection.largest([]))
    }

    func testSelectionPrefersRememberedThenPhone() {
        let devices = [CameraDevice(id: "b", name: "B", kind: .builtIn),
                       CameraDevice(id: "p", name: "P", kind: .continuity),
                       CameraDevice(id: "e", name: "E", kind: .external)]
        XCTAssertEqual(CameraSelection.choose(from: devices, remembered: "e")?.id, "e")
        XCTAssertEqual(CameraSelection.choose(from: devices, remembered: "gone")?.id, "p")
        XCTAssertNil(CameraSelection.choose(from: [], remembered: nil))
    }

    func testDisconnectSwitchesAndReconnectRecovers() async {
        let camera = MockCamera()
        let model = make(camera)
        await model.open()
        XCTAssertEqual(model.state, .ready)
        camera.list = []
        await model.devicesChanged()
        XCTAssertEqual(model.state, .noCamera)
        camera.list = [CameraDevice(id: "phone", name: "Phone", kind: .continuity)]
        await model.devicesChanged()
        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(camera.started, ["usb", "phone"])
    }

    func testSlowWirelessStartIsRetried() async {
        let camera = MockCamera()
        camera.failingStarts = 2
        let model = make(camera)
        await model.open()
        XCTAssertEqual(model.state, .ready)
        await model.close()
    }

    func testReturnsToPhoneWhenItReappears() async {
        let camera = MockCamera()
        let usb = camera.list[0], phone = CameraDevice(id: "phone", name: "Phone", kind: .continuity)
        camera.list = [usb, phone]
        let model = make(camera)
        await model.open()
        camera.list = [usb]
        await model.devicesChanged()
        XCTAssertEqual(model.selected, usb)
        XCTAssertNotNil(model.notice)
        camera.list = [usb, phone]
        await model.devicesChanged()
        XCTAssertEqual(model.selected, phone)
        XCTAssertEqual(camera.started, ["phone", "usb", "phone"])
        await model.close()
    }

    func testChosenCameraIsKeptWhenPhoneAppears() async {
        let camera = MockCamera()
        let model = make(camera, remembered: "usb")
        await model.open()
        camera.list.append(CameraDevice(id: "phone", name: "Phone", kind: .continuity))
        await model.devicesChanged()
        XCTAssertEqual(camera.started, ["usb"])
        await model.close()
    }

    func testSilentCameraIsShownAsInterruptedReconnectedAndRecovers() async {
        let camera = MockCamera()
        let model = make(camera)
        await model.open()
        camera.delivering = false
        for _ in 1..<CameraSessionModel.missesBeforeInterruption { await model.checkHealth() }
        XCTAssertEqual(model.state, .ready)
        await model.checkHealth()
        XCTAssertEqual(model.state, .interrupted)
        model.trigger() // nothing is taken while there is no picture
        XCTAssertEqual(model.state, .interrupted)
        for _ in 0..<CameraSessionModel.missesBetweenReconnects { await model.checkHealth() }
        XCTAssertEqual(camera.started.count, 2)
        XCTAssertEqual(model.state, .interrupted)
        camera.delivering = true
        await model.checkHealth()
        XCTAssertEqual(model.state, .ready)
        await model.close()
    }

    func testAutomaticReconnectsAreBoundedAndRetryResetsThem() async {
        let camera = MockCamera()
        let model = make(camera)
        var interruptions = 0
        model.onInterruption = { _ in interruptions += 1 }
        await model.open()
        camera.delivering = false
        for _ in 0..<60 { await model.checkHealth() }
        XCTAssertEqual(camera.started.count, 1 + CameraSessionModel.maximumReconnects)
        XCTAssertEqual(model.state, .interrupted)
        XCTAssertEqual(interruptions, 1)
        await model.retry()
        XCTAssertEqual(camera.started.count, 2 + CameraSessionModel.maximumReconnects)
        await model.close()
    }

    func testSystemEvents() async {
        let camera = MockCamera()
        let model = make(camera)
        await model.open()
        camera.delivering = false
        await model.handle(.interrupted)
        XCTAssertEqual(model.state, .interrupted)
        camera.delivering = true
        await model.handle(.interruptionEnded)
        XCTAssertEqual(model.state, .ready)
        await model.handle(.runtimeError)
        XCTAssertEqual(camera.started.count, 2)
        XCTAssertEqual(model.state, .ready)
        await model.rescan()
        XCTAssertEqual(camera.rescans, 1)
        await model.close()
        await model.handle(.runtimeError)
        XCTAssertEqual(camera.started.count, 2)
    }

    func testNoAutomaticReconnectWhenSwitchedOff() async {
        let camera = MockCamera()
        let model = CameraSessionModel(provider: camera, healthInterval: .seconds(600), retryDelay: .milliseconds(1),
                                       autoReconnect: { false })
        await model.open()
        camera.delivering = false
        await model.handle(.runtimeError)
        for _ in 0..<20 { await model.checkHealth() }
        XCTAssertEqual(camera.started.count, 1)
        XCTAssertEqual(model.state, .interrupted)
        await model.close()
    }

    func testMonitorReportsSettledChangesWithoutActivatingACamera() async {
        let camera = MockCamera()
        let monitor = CameraMonitor(provider: camera, settle: .milliseconds(30))
        var reports: [(Int, Int)] = []
        monitor.onChange = { reports.append(($0.count, $1.count)) }
        monitor.start()
        let usb = camera.list[0], phone = CameraDevice(id: "phone", name: "Phone", kind: .continuity)
        camera.list = [usb, phone]
        monitor.refresh()
        await wait { reports.count == 1 }
        XCTAssertEqual(reports.first?.0, 1)
        // Gone and back within the settle time: nothing to report.
        camera.list = [usb]
        monitor.refresh()
        camera.list = [usb, phone]
        monitor.refresh()
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(reports.count, 1)
        monitor.rescan()
        XCTAssertEqual(camera.rescans, 1)
        monitor.stop()
        XCTAssertNil(camera.handler)
        XCTAssertTrue(camera.started.isEmpty)
        XCTAssertEqual(camera.requests, 0)
    }

    func testStatusGuidanceAndNotificationFilter() {
        let phone = CameraDevice(id: "p", name: "P", kind: .continuity)
        let desk = CameraDevice(id: "d", name: "D", kind: .deskView)
        let usb = CameraDevice(id: "u", name: "U", kind: .external)
        XCTAssertEqual(CameraStatus.summary(authorization: .denied, devices: [phone]), .accessDenied)
        XCTAssertEqual(CameraStatus.summary(authorization: .notDetermined, devices: [phone, usb]), .phoneListed)
        XCTAssertEqual(CameraStatus.summary(authorization: .authorized, devices: [usb, desk]), .othersOnly(1))
        XCTAssertEqual(CameraStatus.summary(authorization: .authorized, devices: []), .none)
        XCTAssertTrue(CameraStatus.guidance(authorization: .authorized, devices: [phone]).isEmpty)
        XCTAssertEqual(CameraStatus.guidance(authorization: .denied, devices: []), ["camera.help.permission"])
        for key in CameraStatus.guidance(authorization: .authorized, devices: [usb]) {
            XCTAssertNotEqual(L10n.t(key), key)
        }
        XCTAssertEqual(CameraStatus.notifiable([phone, desk, usb], phonesOnly: true), [phone])
        XCTAssertEqual(CameraStatus.notifiable([phone, desk, usb], phonesOnly: false), [phone, usb])
        XCTAssertEqual(CameraDiagnostics.fourCC(0x75736220), "usb ")
        XCTAssertEqual(CameraDiagnostics.fourCC(0), "0")
    }

    func testCameraSettingsSurviveEncoding() throws {
        var settings = AppSettings()
        settings.cameraID = "p"
        settings.cameraName = "Phone"
        settings.cameraNotifications = true
        let decoded = SettingsMigrator.decode(try JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.cameraName, "Phone")
        XCTAssertTrue(decoded.cameraNotifications)
        XCTAssertFalse(AppSettings().cameraNotifications)
    }

    func testStartFailureIsReported() async {
        let camera = MockCamera()
        camera.startFails = true
        let model = make(camera)
        await model.open()
        guard case .failed = model.state else { return XCTFail("\(model.state)") }
        camera.startFails = false
        await model.retry()
        XCTAssertEqual(model.state, .ready)
    }

    func testPhotoIsUsedAndBatchCollects() async {
        let camera = MockCamera()
        camera.photo = try? ImageEncodingService().encode(makeImage(width: 64, height: 32), format: .png, jpegQuality: 1)
        let model = make(camera)
        var processed: [CameraShot] = []
        model.process = { shot, _ in processed.append(shot); return nil }
        model.batchMode = true
        await model.open()
        model.trigger()
        await wait { model.batch.count == 1 }
        XCTAssertEqual(processed.first?.usedVideoFrame, false)
        XCTAssertEqual(processed.first?.box.image.width, 64)
        model.removeFromBatch(model.batch[0].id)
        XCTAssertTrue(model.batch.isEmpty)
    }

    func testFallsBackToVideoFrame() async {
        let camera = MockCamera() // photo capture throws
        let model = make(camera)
        var processed: CameraShot?
        model.process = { shot, _ in processed = shot; return nil }
        await model.open()
        model.trigger()
        await wait { processed != nil }
        XCTAssertEqual(camera.photos, 1)
        XCTAssertEqual(processed?.usedVideoFrame, true)
    }

    func testDelayedCaptureTakesPictureAfterCountdownAndSecondTriggerCancels() async {
        let camera = MockCamera()
        let model = make(camera)
        var count = 0
        model.process = { _, _ in count += 1; return nil }
        await model.open()
        model.delaySeconds = 3
        model.trigger()
        XCTAssertEqual(model.state, .countingDown(3))
        XCTAssertEqual(camera.photos, 0)
        model.trigger()
        XCTAssertEqual(model.state, .ready)
        try? await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(count, 0)
        model.trigger()
        await wait { count == 1 }
    }

    func testCloseReleasesCameraAndDropsPendingCapture() async {
        let camera = MockCamera()
        let model = make(camera)
        var count = 0
        model.process = { _, _ in count += 1; return nil }
        await model.open()
        model.delaySeconds = 3
        model.trigger()
        await model.close()
        try? await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(model.state, .closed)
        XCTAssertEqual(camera.stops, 1)
        XCTAssertNil(camera.handler)
        XCTAssertEqual(count, 0)
    }

    func testScannedPDFPagesBecomeImages() {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 144, height: 72)
        let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        for _ in 0..<2 { context.beginPDFPage(nil); context.endPDFPage() }
        context.closePDF()
        let pages = DeviceImport.pages(ofPDF: data as Data)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages.first?.image.width, 400)
        XCTAssertEqual(pages.first?.image.height, 200)
        XCTAssertTrue(DeviceImport.pages(ofPDF: Data("no".utf8)).isEmpty)
    }

    func testImportReadsPhotoFromPasteboard() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setData(try! ImageEncodingService().encode(makeImage(), format: .png, jpegQuality: 1), forType: .png)
        XCTAssertEqual(DeviceImport.images(from: pasteboard).first?.image.width, 40)
    }

    func testCameraIsNotAScreenCaptureModeAndNeverTheDefault() {
        XCTAssertFalse(CaptureMode.screenModes.contains(.camera))
        var settings = AppSettings()
        settings.defaultMode = .camera
        XCTAssertEqual(settings.validated().defaultMode, .region)
    }
}
