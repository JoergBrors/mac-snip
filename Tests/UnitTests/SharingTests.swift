import ImageIO
import XCTest
@testable import MacSnip

private actor SlowAnalyzer: ImageAnalyzing {
    var calls = 0
    func analyze(_ image: ImageBox, request: AnalysisRequest) async -> ImageAnalysis {
        let language = request.language
        calls += 1
        try? await Task.sleep(for: .milliseconds(50))
        var a = OnDeviceImageAnalyzer.combine(content: ExtractedContent(text: "SECRET-4711"), model: nil,
                                              language: language)
        a.title = "Rechnung"
        a.summary = "Eine Rechnung."
        a.tags = ["Beleg"]
        a.facts = [Fact(label: "Betrag", value: "249,90 EUR")]
        return a
    }
}

@MainActor
final class SharingTests: XCTestCase {
    private let image = ImageBox(image: makeImage(width: 60, height: 40))
    private let analyzer = SlowAnalyzer()
    private var clipboard = MockClipboard()

    override func tearDown() async throws { ShareFiles.removeAll() }

    private func controller() -> ShareController {
        let analyzer = self.analyzer
        return ShareController(encoder: ImageEncodingService(), clipboard: clipboard) {
            await analyzer.analyze($0, request: AnalysisRequest(language: "de"))
        }
    }

    func testImageOnlySharesNoTextAndRunsNoAnalysis() async throws {
        let items = try await controller().items(.imageOnly, image: image, file: nil, analysis: nil)
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(items[0] is URL)
        let calls = await analyzer.calls
        XCTAssertEqual(calls, 0)
    }

    func testDescriptionAndRecognizedTextAreSeparate() async throws {
        let described = try await controller().items(.withDescription, image: image, file: nil, analysis: nil)
        let text = try XCTUnwrap(described.last as? String)
        XCTAssertTrue(text.contains("Rechnung") && text.contains("Betrag: 249,90 EUR"), text)
        XCTAssertFalse(text.contains("SECRET"))
        let recognized = try await controller().items(.withText, image: image, file: nil, analysis: nil)
        XCTAssertEqual(recognized.last as? String, "SECRET-4711")
    }

    func testEmbeddedMetadataWithoutRecognizedText() async throws {
        let items = try await controller().items(.embeddedMetadata, image: image, file: nil, analysis: nil)
        let url = try XCTUnwrap(items.first as? URL)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let iptc = try XCTUnwrap(properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
        XCTAssertEqual(iptc[kCGImagePropertyIPTCObjectName] as? String, "Rechnung")
        XCTAssertEqual(iptc[kCGImagePropertyIPTCKeywords] as? [String], ["Beleg"])
        XCTAssertNil(try Data(contentsOf: url).range(of: Data("SECRET".utf8)))
    }

    func testPackageContainsImageTextAndJSON() async throws {
        let items = try await controller().items(.package, image: image, file: nil, analysis: nil)
        let zip = try XCTUnwrap(items.first as? URL)
        XCTAssertEqual(zip.pathExtension, "zip")
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zipinfo")
        process.arguments = ["-1", zip.path]
        process.standardOutput = pipe
        try process.run()
        let listing = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        for suffix in [".png\n", ".txt", ".png.metadaten.json"] {
            XCTAssertTrue(listing.contains(suffix), listing)
        }
    }

    func testCopyTextActions() async {
        await controller().perform(.copyText, image: image, file: nil) { nil }
        await controller().perform(.copyDescription, image: image, file: nil) { nil }
        XCTAssertEqual(clipboard.texts.first, "SECRET-4711")
        XCTAssertEqual(clipboard.texts.count, 2)
    }

    func testRecordingAndSharingAnalyzeOnlyOnce() async {
        let service = LibraryService(
            library: ImageLibrary(root: ShareFiles.folder, diskCapacity: 1), metadata: MetadataFileWriter(),
            analyzer: analyzer) { AppSettings() }
        let image = self.image
        let first = Task { await service.analysis(for: image) }
        let second = Task { await service.analysis(for: image) }
        _ = await (first.value, second.value)
        let calls = await analyzer.calls
        XCTAssertEqual(calls, 1)
    }
}
