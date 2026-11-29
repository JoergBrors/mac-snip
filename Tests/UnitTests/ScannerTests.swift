import ImageCaptureCore
import PDFKit
import XCTest
@testable import MacSnip

/// Option list as printed by sane-backends 1.4.0 for a real Samsung M267x/287x (xerox_mfp backend).
private let realOptions = """
All options specific to device `xerox_mfp:tcp 192.0.2.1 9400':
  Standard:
    --resolution 75|100|150|200|300|600dpi [150]
        Sets the resolution of the scanned image.
    --mode Lineart|Halftone|Gray|Color [Color]
        Selects the scan mode (e.g., lineart, monochrome, or color).
    --highlight 30..70% (in steps of 10) [inactive]
        Select minimum-brightness to get a white point
    --source Flatbed|ADF|Auto [Flatbed]
        Selects the scan source (such as a document-feeder).
    --jpeg[=(yes|no)] [yes] [advanced]
        JPEG Image Compression
  Geometry:
    -l 0..216.069mm (in steps of 1) [0]
        Top-left x position of scan area.
    -x 0..216.069mm (in steps of 1) [216.069]
        Width of scan-area.
    -y 0..297.18mm (in steps of 1) [297.18]
        Height of scan-area.
"""

private func device(_ provider: String, _ name: String) -> ScannerDevice {
    ScannerDevice(id: "\(provider):\(name)", providerID: provider, localID: name, name: name)
}

private func page(_ width: Int = 200, _ height: Int = 100, dpi: Int = 100) -> ScannedPage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ScannedPage(box: ImageBox(image: context.makeImage()!), dpi: dpi)
}

private final class MockProvider: ScannerProvider, @unchecked Sendable {
    let id: String, priority: Int
    var devices: [ScannerDevice] = []
    var missing: String?
    var delay: Duration = .zero
    var error: ScannerError?
    private(set) var scanned: [ScanSettings] = []
    init(_ id: String, priority: Int = 1) { self.id = id; self.priority = priority }
    func unavailableReason() async -> String? { missing }
    func discover() async throws -> [ScannerDevice] { devices }
    func capabilities(of device: ScannerDevice) async throws -> ScannerCapabilities {
        SANEParser.capabilities(realOptions)
    }
    func scan(_ device: ScannerDevice, settings: ScanSettings,
              progress: @escaping @Sendable (Int, Double?) -> Void) async throws -> [ScannedPage] {
        scanned.append(settings)
        try await Task.sleep(for: delay)
        if let error { throw error }
        progress(1, 1)
        return [page(), page()]
    }
}

private struct MockRunner: ProcessRunning {
    let handler: @Sendable ([String], [String: String]) throws -> ProcessResult
    func run(_ executable: URL, arguments: [String], environment: [String: String], timeout: Duration,
             onError: @escaping @Sendable (String) -> Void) async throws -> ProcessResult {
        try handler(arguments, environment)
    }
}

private func sane(_ handler: @escaping @Sendable ([String], [String: String]) throws -> ProcessResult) -> SANEProvider {
    var provider = SANEProvider(runner: MockRunner(handler: handler))
    provider.executable = { URL(fileURLWithPath: "/mock/scanimage") }
    return provider
}

@MainActor
final class ScannerTests: XCTestCase {
    func testParsesRealDeviceCapabilities() {
        let c = SANEParser.capabilities(realOptions)
        XCTAssertEqual(c.resolutions, [75, 100, 150, 200, 300, 600])
        XCTAssertEqual(c.modes, ["Lineart", "Halftone", "Gray", "Color"])
        XCTAssertEqual(c.sources, ["Flatbed", "ADF", "Auto"])
        XCTAssertEqual(c.maximumArea?.width ?? 0, 216.069, accuracy: 0.001)
        XCTAssertEqual(SANEParser.resolutions("50..1200dpi (in steps of 1)"), [75, 100, 150, 200, 300, 600, 1200])
        XCTAssertEqual(SANEParser.progress("Progress: 3.0%\rProgress: 42.5%\r"), 0.425)
        XCTAssertNil(SANEParser.progress("warming up"))
        let devices = SANEParser.devices("backend:tcp 192.0.2.1 9400\tMaker Model\nnoise\n", providerID: "sane")
        XCTAssertEqual(devices.map(\.name), ["Maker Model"])
        XCTAssertEqual(devices.first?.localID, "backend:tcp 192.0.2.1 9400")
    }

    func testSettingsAreFittedToTheDevice() {
        let c = SANEParser.capabilities(realOptions)
        let fitted = ScanSettings(resolution: 400, mode: "x", source: nil, paper: .legal, duplex: true).fitted(to: c)
        XCTAssertEqual(fitted.resolution, 300)
        XCTAssertEqual(fitted.mode, "Color")
        XCTAssertEqual(fitted.source, "Flatbed")
        XCTAssertEqual(fitted.paper, .automatic, "legal is longer than the glass")
        XCTAssertFalse(fitted.duplex)
        XCTAssertEqual(ScanSettings(paper: .a4).fitted(to: c).paper, .a4)
    }

    func testEachSourceHasItsOwnArea() async throws {
        let provider = sane { arguments, _ in
            let long = arguments.contains("ADF") || arguments.contains("Auto") || !arguments.contains("--source")
            let output = long ? realOptions.replacingOccurrences(of: "297.18", with: "355.6") : realOptions
            return ProcessResult(status: 0, output: output, errorOutput: "")
        }
        let c = try await provider.capabilities(of: device("sane", "a"))
        XCTAssertEqual(c.area(for: "Flatbed")?.height ?? 0, 297.18, accuracy: 0.01)
        XCTAssertEqual(c.area(for: "ADF")?.height ?? 0, 355.6, accuracy: 0.01)
        XCTAssertEqual(ScanSettings(source: "ADF", paper: .legal).fitted(to: c).paper, .legal)
        XCTAssertEqual(ScanSettings(source: "Flatbed", paper: .legal).fitted(to: c).paper, .automatic)
        XCTAssertEqual(ScanSettings(source: "ADF").resolved(for: c, region: "DE").paper, .a4)
        XCTAssertEqual(ScanSettings(source: "ADF").resolved(for: c, region: "US").paper, .letter)
        XCTAssertEqual(ScanSettings(source: "Flatbed").resolved(for: c, region: "DE").paper, .maximum)
        XCTAssertEqual(ScanSettings(source: "ADF", paper: .maximum).resolved(for: c, region: "DE").paper, .maximum)
    }

    func testArgumentsAreSeparateAndBatchOnlyForFeeder() {
        let d = device("sane", "x; rm -rf /"), folder = URL(fileURLWithPath: "/tmp/s")
        let flat = SANEProvider.arguments(device: d, settings: ScanSettings(resolution: 300, source: "Flatbed", paper: .a4), directory: folder)
        XCTAssertEqual(flat[1], "x; rm -rf /", "passed as one argument, never through a shell")
        XCTAssertTrue(flat.contains("-o"))
        XCTAssertEqual(flat[flat.firstIndex(of: "-x")! + 1], "210")
        let sheet = SANEProvider.arguments(device: d, settings: ScanSettings(source: "ADF", paper: .a4), directory: folder)
        XCTAssertFalse(sheet.contains("-x"))
        XCTAssertEqual(sheet[sheet.firstIndex(of: "-y")! + 1], "297")
        let feeder = SANEProvider.arguments(device: d, settings: ScanSettings(source: "ADF"), directory: folder)
        XCTAssertTrue(feeder.contains { $0.hasPrefix("--batch=") })
        XCTAssertFalse(feeder.contains("-o"))
    }

    func testManualDeviceValidationAndOwnConfiguration() async throws {
        XCTAssertTrue(SANEManualDevice(backend: "xerox_mfp", line: "tcp host 9400").isValid)
        XCTAssertFalse(SANEManualDevice(backend: "../etc", line: "x").isValid)
        XCTAssertFalse(SANEManualDevice(backend: "a", line: "x\ny").isValid)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        var provider = sane { _, environment in
            ProcessResult(status: 0, output: environment["SANE_CONFIG_DIR"] ?? "", errorOutput: "")
        }
        provider.configurationDirectory = folder
        _ = try await provider.discover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "nothing is written without an entry")
        provider.manual = { SANEManualDevice(backend: "demo", line: "tcp host 1") }
        _ = try await provider.discover()
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("dll.conf"), encoding: .utf8), "demo\n")
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("demo.conf"), encoding: .utf8), "tcp host 1\n")
    }

    func testScanLoadsTransferredPagesAndRemovesFiles() async throws {
        let tiff = try ImageEncodingService().encode(page(60, 40).box.image, format: .tiff, jpegQuality: 1)
        let used = Box()
        let provider = sane { arguments, _ in
            let batch = arguments.first { $0.hasPrefix("--batch=") }!.dropFirst(8)
            for n in 1...2 {
                let path = batch.replacingOccurrences(of: "%04d", with: "000\(n)")
                try tiff.write(to: URL(fileURLWithPath: path))
                used.value = URL(fileURLWithPath: path).deletingLastPathComponent().path
            }
            return ProcessResult(status: SANEProvider.outOfDocuments, output: "", errorOutput: "")
        }
        let pages = try await provider.scan(device("sane", "a"), settings: ScanSettings(resolution: 200, source: "ADF")) { _, _ in }
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages.first?.dpi, 200)
        XCTAssertEqual(pages.first?.box.image.width, 60)
        XCTAssertFalse(FileManager.default.fileExists(atPath: used.value))
    }

    func testScanFailureCarriesTheProvidersMessage() async {
        let provider = sane { _, _ in ProcessResult(status: 9, output: "", errorOutput: "Progress: 1%\nscanimage: device busy\n") }
        do {
            _ = try await provider.scan(device("sane", "a"), settings: ScanSettings(source: "Flatbed")) { _, _ in }
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? ScannerError, .failed("scanimage: device busy")) }
    }

    func testMissingDependencyIsAReasonNotAFailure() async {
        var provider = SANEProvider()
        provider.executable = { nil }
        let found = await ScannerRegistry(providers: [provider]).discover()
        XCTAssertTrue(found.devices.isEmpty)
        XCTAssertNotNil(found.problems["sane"])
    }

    func testHigherPriorityWinsDuplicates() async {
        let native = MockProvider("ica", priority: 20), other = MockProvider("sane", priority: 10)
        native.devices = [device("ica", "Maker M100 (ABC123)")]
        other.devices = [device("sane", "maker m100"), device("sane", "Other 5")]
        let found = await ScannerRegistry(providers: [other, native]).discover()
        XCTAssertEqual(found.devices.map(\.id), ["ica:Maker M100 (ABC123)", "sane:Other 5"])
        let twins = [device("sane", "Twin"), ScannerDevice(id: "sane:2", providerID: "sane", localID: "2", name: "Twin")]
        XCTAssertEqual(ScannerRegistry.deduplicated([(1, twins)]).count, 2)
    }

    private func wait(_ condition: () -> Bool) async {
        for _ in 0..<600 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(condition())
    }

    func testSessionScansRemembersAndPreviewKeepsNothing() async {
        let provider = MockProvider("mock")
        provider.devices = [device("mock", "A")]
        var remembered = ScannerSessionModel.Preferences()
        let model = ScannerSessionModel(registry: ScannerRegistry(providers: [provider]),
                                        preferences: .init(rotate: false)) { remembered = $0 }
        var delivered = 0
        model.onPages = { delivered += $0.count }
        await model.search()
        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(remembered.settings.resolution, 300)
        model.scanPreview()
        await wait { model.preview != nil && model.state == .ready }
        XCTAssertEqual(provider.scanned.last?.resolution, 75)
        XCTAssertTrue(model.pages.isEmpty)
        model.scan()
        await wait { model.pages.count == 2 }
        XCTAssertEqual(delivered, 2)
        model.close()
        XCTAssertTrue(model.pages.isEmpty)
    }

    func testCancelDropsTheScanAndErrorsAreShown() async {
        let provider = MockProvider("mock")
        provider.devices = [device("mock", "A")]
        provider.delay = .milliseconds(200)
        let model = ScannerSessionModel(registry: ScannerRegistry(providers: [provider]), preferences: .init(rotate: false))
        await model.search()
        model.scan()
        model.cancel()
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(model.pages.isEmpty)
        XCTAssertEqual(model.state, .ready)
        provider.delay = .zero
        provider.error = .noPages
        var reported: String?
        model.onFinished = { reported = $0 }
        model.scan()
        await wait { reported != nil }
        XCTAssertEqual(model.state, .failed(L10n.t("scan.error.noPages")))
    }

    func testProcessRunnerRunsCancelsAndTimesOut() async throws {
        let runner = ProcessRunner()
        let result = try await runner.run(URL(fileURLWithPath: "/bin/echo"), arguments: ["$HOME", ";"], environment: [:],
                                          timeout: .seconds(5)) { _ in }
        XCTAssertEqual(result.output, "$HOME ;\n")
        do {
            _ = try await runner.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["30"], environment: [:],
                                     timeout: .milliseconds(100)) { _ in }
            XCTFail("expected timeout")
        } catch { XCTAssertEqual(error as? ScannerError, .timedOut) }
        let task = Task {
            try await runner.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["30"], environment: [:],
                                 timeout: .seconds(60)) { _ in }
        }
        try await Task.sleep(for: .milliseconds(100))
        let started = Date()
        task.cancel()
        let cancelled = try await task.value
        XCTAssertNotEqual(cancelled.status, 0)
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    func testManyShortProcessesAllFinish() async throws {
        let runner = ProcessRunner()
        let finished = try await withThrowingTaskGroup(of: Int32.self) { group in
            for _ in 0..<400 {
                group.addTask {
                    try await runner.run(URL(fileURLWithPath: "/usr/bin/true"), arguments: [], environment: [:],
                                         timeout: .seconds(30)) { _ in }.status
                }
            }
            var count = 0
            for try await status in group where status == 0 { count += 1 }
            return count
        }
        XCTAssertEqual(finished, 400)
    }

    func testSearchablePDFHasPageSizeAndText() throws {
        let lines = [PDFTextLine(text: "Invoice 4711", box: CGRect(x: 0.1, y: 0.7, width: 0.6, height: 0.1))]
        let data = try XCTUnwrap(DocumentProcessor.searchablePDF([(page(850, 1100), lines), (page(), [])]))
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 2)
        XCTAssertEqual(pdf.page(at: 0)?.bounds(for: .mediaBox).size.width ?? 0, 612, accuracy: 0.5)
        XCTAssertEqual(pdf.page(at: 1)?.bounds(for: .mediaBox).size.width ?? 0, 144, accuracy: 0.5)
        XCTAssertTrue(pdf.string?.contains("Invoice 4711") == true, pdf.string ?? "")
    }

    func testImageCaptureDelegateMethodsAreVisibleToTheSystem() {
        let service = ImageCaptureService()
        for name in ["deviceBrowser:didAddDevice:moreComing:", "deviceBrowser:didRemoveDevice:moreGoing:",
                     "didRemoveDevice:", "device:didOpenSessionWithError:", "scannerDevice:didSelectFunctionalUnit:error:",
                     "scannerDevice:didScanToURL:", "scannerDevice:didCompleteScanWithError:"] {
            XCTAssertTrue(service.responds(to: NSSelectorFromString(name)), name)
        }
    }
}

private final class Box: @unchecked Sendable { var value = "" }
