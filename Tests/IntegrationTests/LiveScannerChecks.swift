import PDFKit
import XCTest
@testable import MacSnip

/// Talks to a real scanner. Runs only when `build.noindex/scanner-live.txt` exists with the SANE backend in the first
/// line and its configuration line in the second. A third line `scan` also performs a real flatbed scan.
final class LiveScannerChecks: XCTestCase {
    func testLiveSANEScanner() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build.noindex/scanner-live.txt")
        guard let lines = try? String(contentsOf: file, encoding: .utf8).split(whereSeparator: \.isNewline).map(String.init),
              lines.count >= 2 else { throw XCTSkip("no live scanner configured") }
        var provider = SANEProvider()
        let manual = SANEManualDevice(backend: lines[0], line: lines[1])
        provider.manual = { manual }
        provider.configurationDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: provider.configurationDirectory) }
        let devices = try await provider.discover()
        guard let device = devices.first else {
            throw XCTSkip("no device listed; check that macOS allows the test host access to the local network")
        }
        let capabilities = try await provider.capabilities(of: device)
        print("LIVE device=\(device.name) resolutions=\(capabilities.resolutions) modes=\(capabilities.modes) sources=\(capabilities.sources) area=\(String(describing: capabilities.maximumArea)) perSource=\(capabilities.sourceAreas.mapValues { Int($0.height) }.sorted { $0.key < $1.key })")
        XCTAssertFalse(capabilities.resolutions.isEmpty)
        guard lines.count > 2, lines[2] == "scan" else { return }
        let settings = ScanSettings(resolution: 150, mode: "Color", source: lines.count > 3 ? lines[3] : "Flatbed")
            .resolved(for: capabilities)
        let started = Date()
        let fractions = Fractions()
        let raw = try await provider.scan(device, settings: settings) { _, fraction in fractions.add(fraction) }
        let first = try XCTUnwrap(raw.first)
        print("LIVE scan pages=\(raw.count) size=\(first.box.image.width)x\(first.box.image.height) "
            + "seconds=\(Int(Date().timeIntervalSince(started))) progressReports=\(fractions.count)")
        let results = raw.map { scanned in
            let page = DocumentProcessor.process(scanned, straighten: false, rotate: true)
            return (page: page, lines: DocumentProcessor.recognize(page.box.image))
        }
        let pdf = try XCTUnwrap(DocumentProcessor.searchablePDF(results))
        let folder = file.deletingLastPathComponent().appendingPathComponent("scanner-live")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (index, result) in results.enumerated() {
            try ImageEncodingService().encode(result.page.box.image, format: .png, jpegQuality: 1)
                .write(to: folder.appendingPathComponent("page-\(index + 1).png"))
            print("LIVE page \(index + 1) size=\(result.page.box.image.width)x\(result.page.box.image.height) "
                + "lines=\(result.lines.count)")
        }
        try pdf.write(to: folder.appendingPathComponent("scan.pdf"))
        let document = try XCTUnwrap(PDFDocument(data: pdf))
        let box = try XCTUnwrap(document.page(at: 0)).bounds(for: .mediaBox)
        // Only counts are printed: the content of the document stays out of the log.
        print("LIVE pdf pages=\(document.pageCount) characters=\(document.string?.count ?? 0) "
            + "points=\(Int(box.width))x\(Int(box.height))")
    }
}

private final class Fractions: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []
    func add(_ value: Double?) { if let value { lock.withLock { values.append(value) } } }
    var count: Int { lock.withLock { values.count } }
}
