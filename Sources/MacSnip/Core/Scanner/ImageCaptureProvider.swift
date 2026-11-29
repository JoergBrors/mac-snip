import Foundation
@preconcurrency import ImageCaptureCore

/// Apple's ImageCaptureCore: scanners macOS itself supports (USB, AirScan/eSCL, installed drivers).
struct ImageCaptureProvider: ScannerProvider {
    let id = "ica"
    let priority = 20
    let service: ImageCaptureService

    func unavailableReason() async -> String? { nil }
    func discover() async throws -> [ScannerDevice] { await service.discover(providerID: id) }
    func capabilities(of device: ScannerDevice) async throws -> ScannerCapabilities {
        try await service.capabilities(of: device.localID)
    }
    func scan(_ device: ScannerDevice, settings: ScanSettings,
              progress: @escaping @Sendable (Int, Double?) -> Void) async throws -> [ScannedPage] {
        try await service.scan(device.localID, settings: settings, progress: progress)
    }
}

/// Names of the ImageCaptureCore values shown as modes and sources.
enum ICAChoice {
    static let modes = ["Color", "Gray", "Lineart"]
    static let flatbed = "Flatbed", feeder = "ADF"
}

/// Owns the device browser and the open scanner. ImageCaptureCore calls its delegates on the main thread.
@MainActor
final class ImageCaptureService: NSObject {
    private var browser: ICDeviceBrowser?
    private var scanners: [String: ICScannerDevice] = [:]
    static let browseTime: Duration = .seconds(5)
    static let responseTimeout: Duration = .seconds(30)

    private var waiting: CheckedContinuation<Void, Error>?
    private var expected: Event?
    private var files: [URL] = []
    private var pageProgress: (@Sendable (Int, Double?) -> Void)?

    private enum Event: Equatable { case opened, selected, scanned }

    func discover(providerID: String) async -> [ScannerDevice] {
        if browser == nil {
            let new = ICDeviceBrowser()
            new.delegate = self
            new.browsedDeviceTypeMask = ICDeviceTypeMask(rawValue:
                ICDeviceTypeMask.scanner.rawValue | ICDeviceLocationTypeMask.local.rawValue
                    | ICDeviceLocationTypeMask.shared.rawValue | ICDeviceLocationTypeMask.bonjour.rawValue)!
            new.start()
            browser = new
            try? await Task.sleep(for: Self.browseTime) // devices are announced one by one
        }
        return scanners.map { key, device in
            ScannerDevice(id: "\(providerID):\(key)", providerID: providerID, localID: key, name: device.name ?? key)
        }.sorted { $0.name < $1.name }
    }

    /// Waits for one delegate callback.
    private func wait(for event: Event, timeout: Duration, start: () -> Void) async throws {
        guard waiting == nil else { throw ScannerError.failed(L10n.t("scan.error.busy")) }
        let timer = Task { [weak self] in
            try await Task.sleep(for: timeout)
            self?.finish(event, error: ScannerError.timedOut)
        }
        defer { timer.cancel() }
        try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            expected = event
            start()
        }
    }

    private func finish(_ event: Event?, error: Error?) {
        guard let continuation = waiting, event == nil || event == expected else { return }
        waiting = nil
        expected = nil
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }

    private func open(_ key: String) async throws -> ICScannerDevice {
        guard let device = scanners[key] else { throw ScannerError.failed(L10n.t("scan.error.gone")) }
        device.delegate = self
        if !device.hasOpenSession {
            try await wait(for: .opened, timeout: Self.responseTimeout) { device.requestOpenSession() }
        }
        return device
    }

    private func select(_ type: ICScannerFunctionalUnitType, on device: ICScannerDevice) async throws {
        try await wait(for: .selected, timeout: Self.responseTimeout) { device.requestSelect(type) }
    }

    func capabilities(of key: String) async throws -> ScannerCapabilities {
        let device = try await open(key)
        let types = device.availableFunctionalUnitTypes.map(\.uintValue)
        var result = ScannerCapabilities()
        if types.contains(ICScannerFunctionalUnitType.flatbed.rawValue) { result.sources.append(ICAChoice.flatbed) }
        if types.contains(ICScannerFunctionalUnitType.documentFeeder.rawValue) { result.sources.append(ICAChoice.feeder) }
        guard let first = result.sources.first else { throw ScannerError.unsupported }
        try await select(first == ICAChoice.flatbed ? .flatbed : .documentFeeder, on: device)
        let unit = device.selectedFunctionalUnit
        let preferred = unit.preferredResolutions.isEmpty ? unit.supportedResolutions : unit.preferredResolutions
        result.resolutions = Array(preferred.prefix(20))
        result.modes = ICAChoice.modes
        unit.measurementUnit = .centimeters
        func area(_ unit: ICScannerFunctionalUnit) -> CGSize {
            CGSize(width: unit.physicalSize.width * 10, height: unit.physicalSize.height * 10)
        }
        result.maximumArea = area(unit)
        result.sourceAreas[first] = area(unit)
        if types.contains(ICScannerFunctionalUnitType.documentFeeder.rawValue) {
            try await select(.documentFeeder, on: device)
            let feederUnit = device.selectedFunctionalUnit
            feederUnit.measurementUnit = .centimeters
            result.sourceAreas[ICAChoice.feeder] = area(feederUnit)
            result.supportsDuplex = (feederUnit as? ICScannerFunctionalUnitDocumentFeeder)?
                .supportsDuplexScanning ?? false
        }
        return result
    }

    func scan(_ key: String, settings: ScanSettings,
              progress: @escaping @Sendable (Int, Double?) -> Void) async throws -> [ScannedPage] {
        let device = try await open(key)
        let feeder = settings.source == ICAChoice.feeder
        try await select(feeder ? .documentFeeder : .flatbed, on: device)
        let unit = device.selectedFunctionalUnit
        if let resolution = settings.resolution, unit.supportedResolutions.contains(resolution) {
            unit.resolution = resolution
        }
        switch settings.mode {
        case "Lineart": unit.pixelDataType = .BW; unit.bitDepth = .depth1Bit
        case "Gray": unit.pixelDataType = .gray; unit.bitDepth = .depth8Bits
        default: unit.pixelDataType = .RGB; unit.bitDepth = .depth8Bits
        }
        unit.measurementUnit = .centimeters
        let size = settings.paper.millimetres.map { NSSize(width: $0.width / 10, height: $0.height / 10) }
            ?? unit.physicalSize
        unit.scanArea = NSRect(origin: .zero, size: size)
        (unit as? ICScannerFunctionalUnitDocumentFeeder)?.duplexScanningEnabled = settings.duplex

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("macsnip-scan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        device.transferMode = .fileBased
        device.downloadsDirectory = directory
        device.documentName = "page"
        device.documentUTI = "public.tiff"
        files = []
        pageProgress = progress
        defer { pageProgress = nil }
        try await withTaskCancellationHandler {
            try await wait(for: .scanned, timeout: .seconds(600)) { device.requestScan() }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.scanners[key]?.cancelScan()
                self?.finish(nil, error: CancellationError())
            }
        }
        let pages = files.compactMap { url -> ScannedPage? in
            guard let data = try? Data(contentsOf: url), let box = ImageBox.decode(data) else { return nil }
            return ScannedPage(box: ImageBox(image: box.image), dpi: Int(unit.resolution))
        }
        guard !pages.isEmpty else { throw ScannerError.noPages }
        return pages
    }

    func stop() {
        scanners.values.filter(\.hasOpenSession).forEach { $0.requestCloseSession() }
        browser?.stop()
        browser = nil
        scanners = [:]
        finish(nil, error: CancellationError())
    }

    private static func key(_ device: ICDevice) -> String { device.uuidString ?? device.name ?? "scanner" }
}

extension ImageCaptureService: @preconcurrency ICDeviceBrowserDelegate, @preconcurrency ICScannerDeviceDelegate {
    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        if let scanner = device as? ICScannerDevice { scanners[Self.key(scanner)] = scanner }
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        if scanners.removeValue(forKey: Self.key(device)) != nil {
            finish(nil, error: ScannerError.failed(L10n.t("scan.error.gone")))
        }
    }

    func didRemove(_ device: ICDevice) {
        scanners.removeValue(forKey: Self.key(device))
        finish(nil, error: ScannerError.failed(L10n.t("scan.error.gone")))
    }

    func device(_ device: ICDevice, didOpenSessionWithError error: Error?) { finish(.opened, error: error) }
    func device(_ device: ICDevice, didCloseSessionWithError error: Error?) {}

    func scannerDevice(_ scanner: ICScannerDevice, didSelect functionalUnit: ICScannerFunctionalUnit, error: Error?) {
        finish(.selected, error: error)
    }

    func scannerDevice(_ scanner: ICScannerDevice, didScanTo url: URL) {
        files.append(url)
        pageProgress?(files.count, nil)
    }

    func scannerDevice(_ scanner: ICScannerDevice, didCompleteScanWithError error: Error?) {
        finish(.scanned, error: error)
    }
}
