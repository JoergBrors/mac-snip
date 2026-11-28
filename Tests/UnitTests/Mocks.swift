import AppKit
import XCTest
@testable import MacSnip

func makeImage(width: Int = 8, height: Int = 6, gray: CGFloat = 0.5) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}

let primaryDisplay = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), scale: 2)

final class MemorySettingsRepository: SettingsRepository {
    var settings = AppSettings()
    var last: LastCaptureRecord?
    func load() -> AppSettings { settings }
    func save(_ s: AppSettings) { settings = s }
    func loadLastCapture() -> LastCaptureRecord? { last }
    func saveLastCapture(_ r: LastCaptureRecord?) { last = r }
}

struct StubBookmarks: BookmarkServicing {
    func selectedFolder() -> URL? { nil }
    func select(folder: URL) throws {}
    func reset() {}
}

@MainActor final class StubLaunch: LaunchAtLoginServicing {
    var status: LaunchAtLoginStatus = .disabled
    func setEnabled(_ enabled: Bool) throws { status = enabled ? .enabled : .disabled }
}

@MainActor final class StubPermissions: PermissionsServicing {
    var state: PermissionState = .granted
    func refresh() -> PermissionState { state }
    func request() -> PermissionState { state }
    func openSystemSettings() {}
}

@MainActor final class StubGeometry: DisplayGeometryServicing {
    var list = [primaryDisplay]
    var signature = "a"
    func displays() -> [DisplayInfo] { list }
    var primaryHeight: CGFloat { 900 }
    func displayUnderMouse() -> DisplayInfo? { list.first }
    func configurationSignature() -> String { signature }
}

/// Records the order of pipeline steps across mocks.
@MainActor final class EventLog { var events: [String] = [] }

final class MockCapturer: ScreenCapturing, @unchecked Sendable {
    let log: EventLog
    var error: CaptureError?
    var plans: [CompositionPlan] = []
    init(log: EventLog) { self.log = log }
    func capture(plan: CompositionPlan, includeCursor: Bool) async throws -> CGImage {
        plans.append(plan)
        await MainActor.run { log.events.append("capture") }
        if let error { throw error }
        return makeImage()
    }
    func captureWindow(id: CGWindowID, includeCursor: Bool, includeShadow: Bool) async throws -> CGImage {
        await MainActor.run { log.events.append("captureWindow") }
        if let error { throw error }
        return makeImage()
    }
}

@MainActor final class MockRegionSelector: RegionSelecting {
    let log: EventLog
    var result: CGRect? = CGRect(x: 10, y: 20, width: 100, height: 50)
    init(log: EventLog) { self.log = log }
    func selectRegion() async -> CGRect? { log.events.append("select"); return result }
    func cancel() {}
}

@MainActor final class MockWindowSelector: WindowSelecting {
    var result: WindowSelection?
    func selectWindow() async -> WindowSelection? { result }
    func cancel() {}
}

@MainActor final class MockClipboard: ClipboardServicing {
    var fail = false
    var images = 0
    var paths: [URL] = []
    var fileURLs: [URL] = []
    func copyImage(png: Data, tiff: Data) throws { if fail { throw ClipboardError.writeFailed }; images += 1 }
    func copyFilePath(_ url: URL) throws { paths.append(url) }
    func copyFileURL(_ url: URL) throws { fileURLs.append(url) }
    var texts: [String] = []
    func copyText(_ text: String) throws { texts.append(text) }
}

final class MockStorage: FileStoring, @unchecked Sendable {
    var error: StorageError?
    var requests: [SaveRequest] = []
    func save(data: Data, request: SaveRequest) async throws -> URL {
        requests.append(request)
        if let error { throw error }
        return request.directory.appendingPathComponent("shot.png")
    }
}

@MainActor final class MockRecorder: ImageRecording {
    var records: [(source: ImageSource, savedURL: URL?)] = []
    func record(_ image: ImageBox, source: ImageSource, mode: CaptureMode?, savedURL: URL?, date: Date) {
        records.append((source, savedURL))
    }
}

@MainActor final class MockHotkeyBackend: HotkeyBackend {
    var eventHandler: ((Int, HotkeyEvent) -> Void)?
    func send(_ keyCode: UInt32, _ event: HotkeyEvent) {
        if let token = active.first(where: { $0.value == keyCode })?.key { eventHandler?(token, event) }
    }
    var statusForKey: [UInt32: Int32] = [:]
    var active: [Int: UInt32] = [:]
    var registerCalls = 0
    private var next = 1
    func register(keyCode: UInt32, modifiers: UInt32) -> (status: Int32, token: Int) {
        registerCalls += 1
        let status = statusForKey[keyCode] ?? 0
        defer { next += 1 }
        if status == 0 { active[next] = keyCode }
        return (status, next)
    }
    func unregister(token: Int) { active[token] = nil }
}
