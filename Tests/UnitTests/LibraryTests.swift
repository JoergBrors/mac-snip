import XCTest
@testable import MacSnip

private func item(daysAgo: Double, bytes: Int64 = 100, now: Date) -> ArchivedImage {
    ArchivedImage(id: UUID(), date: now.addingTimeInterval(-daysAgo * 86_400), source: .capture, mode: .region,
                width: 1, height: 1, imageFile: "a", thumbnailFile: "b", byteSize: bytes,
                contentHash: UUID().uuidString, savedPath: nil, analysis: nil)
}

private struct StubDescriber: ImageDescribing {
    var result: ModelDescription?
    func describe(_ image: ImageBox, content: ExtractedContent, language: String) async -> ModelDescription? { result }
}

private actor CountingAnalyzer: ImageAnalyzing {
    var calls = 0
    func analyze(_ image: ImageBox, request: AnalysisRequest) async -> ImageAnalysis {
        let language = request.language
        calls += 1
        return OnDeviceImageAnalyzer.combine(
            content: ExtractedContent(text: "Invoice 4711\nhttps://example.com"), model: nil, language: language)
    }
}

final class LibraryPolicyTests: XCTestCase {
    func testQuotaNeverExceedsFivePercent() {
        XCTAssertEqual(LibraryQuota.ceiling(diskCapacity: 500_000_000_000), 25_000_000_000)
        XCTAssertEqual(LibraryQuota.effectiveBytes(requestedMegabytes: 1000, diskCapacity: 500_000_000_000), 1_000_000_000)
        XCTAssertEqual(LibraryQuota.effectiveBytes(requestedMegabytes: 100_000, diskCapacity: 500_000_000_000), 25_000_000_000)
        XCTAssertEqual(LibraryQuota.effectiveBytes(requestedMegabytes: 1000, diskCapacity: 0), 0)
    }

    func testRetentionByCountSizeAndAge() {
        let now = Date()
        let items = [item(daysAgo: 3, now: now), item(daysAgo: 1, now: now), item(daysAgo: 2, now: now),
                     item(daysAgo: 40, now: now)]
        func kept(_ count: Int, _ bytes: Int64) -> [ArchivedImage] {
            LibraryRetention.apply(items, limits: .init(maxItems: count, maxBytes: bytes, retentionDays: 30), now: now).kept
        }
        XCTAssertEqual(kept(10, 10_000), [items[1], items[2], items[0]])
        XCTAssertEqual(kept(2, 10_000), [items[1], items[2]])
        XCTAssertEqual(kept(10, 150), [items[1]])
    }

    func testTextEntities() {
        let e = TextEntities.detect(in: "Mail info@example.com, see https://example.com/a, call +49 30 1234567")
        XCTAssertEqual(e.emails, ["info@example.com"])
        XCTAssertEqual(e.links, ["https://example.com/a"])
        XCTAssertEqual(e.phoneNumbers.count, 1)
    }

    func testFallbackAnalysisWithoutModel() {
        let a = OnDeviceImageAnalyzer.combine(content: ExtractedContent(text: "Title line\nmore", labels: ["paper"]),
                                              model: nil, language: "en")
        XCTAssertEqual(a.title, "Title line")
        XCTAssertEqual(a.engine, .vision)
        XCTAssertEqual(a.tags, ["paper"])
    }

    func testModelDescriptionIsMergedWithExtractedData() async {
        let model = ModelDescription(title: "T", summary: "S", category: .document, tags: ["x"],
                                     facts: [Fact(label: "a", value: "b")], engine: .appleIntelligenceText)
        let a = await OnDeviceImageAnalyzer(describer: StubDescriber(result: model))
            .analyze(ImageBox(image: makeImage(width: 40, height: 40)), request: AnalysisRequest(language: "de"))
        XCTAssertEqual(a.title, "T")
        XCTAssertEqual(a.category, .document)
        XCTAssertEqual(a.facts.count, 1)
    }

    func testSearch() {
        var i = item(daysAgo: 0, now: Date())
        XCTAssertTrue(i.matches(""))
        XCTAssertFalse(i.matches("invoice"))
        i.analysis = OnDeviceImageAnalyzer.combine(content: ExtractedContent(text: "Invoice"), model: nil, language: "en")
        XCTAssertTrue(i.matches("invoice"))
    }

    @MainActor func testClipboardFilter() {
        XCTAssertTrue(ClipboardMonitor.shouldRecord(types: ["public.png"]))
        XCTAssertTrue(ClipboardMonitor.shouldRecord(types: ["public.tiff", "public.html"]))
        XCTAssertFalse(ClipboardMonitor.shouldRecord(types: ["public.utf8-plain-text"]))
        XCTAssertFalse(ClipboardMonitor.shouldRecord(types: ["public.png", "org.nspasteboard.ConcealedType"]))
        XCTAssertFalse(ClipboardMonitor.shouldRecord(types: ["public.tiff", "public.rtf"]))
    }
}

@MainActor
final class PreviewPanelTests: XCTestCase {
    func testPreviewAndCountdownStayVisibleWhenAppIsInactive() throws {
        let preview = PreviewController(encoder: ImageEncodingService()) { _ in }
        preview.show(image: makeImage(width: 40, height: 30), fileURL: nil, seconds: 30)
        defer { preview.dismiss() }
        let countdown = CountdownPanelController {}
        countdown.update(remaining: 3)
        defer { countdown.hide() }
        let panels = NSApp.windows.compactMap { $0 as? NSPanel }.filter(\.isVisible)
        XCTAssertGreaterThanOrEqual(panels.count, 2)
        XCTAssertTrue(panels.allSatisfy { !$0.hidesOnDeactivate })
    }

    func testShareFileIsAPNG() throws {
        let url = try ShareFiles.write(makeImage(), encoder: ImageEncodingService())
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        XCTAssertEqual(url.pathExtension, "png")
        XCTAssertNotNil(NSImage(contentsOf: url))
    }
}

@MainActor
final class LibraryStorageTests: XCTestCase {
    private var root: URL!
    private let limits = LibraryLimits(maxItems: 10, maxBytes: 50_000_000, retentionDays: 30)

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("MacSnipLibrary-\(UUID().uuidString)")
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private func library() -> ImageLibrary {
        ImageLibrary(root: root.appendingPathComponent("lib"), diskCapacity: 500_000_000_000)
    }
    private func box(_ gray: CGFloat, width: Int = 600) -> ImageBox {
        ImageBox(image: makeImage(width: width, height: 400, gray: gray))
    }
    private func insert(_ library: ImageLibrary, _ image: ImageBox, saved: String? = nil, age: Double = 0) async -> ArchivedImage? {
        await library.add(image, source: .clipboard, mode: nil, savedPath: saved,
                          date: Date().addingTimeInterval(-age), limits: limits)
    }

    func testStoresCompressedAndDeduplicates() async throws {
        let lib = library()
        let first = await insert(lib, box(0.2), age: 100)
        let again = await insert(lib, box(0.2))
        XCTAssertEqual(first?.id, again?.id)
        let all = await lib.all()
        XCTAssertEqual(all.count, 1)
        XCTAssertLessThan(all[0].byteSize, 600 * 400, "far below the raw size")
        let url = await lib.imageURL(for: all[0])
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let reloaded = await library().all()
        XCTAssertEqual(reloaded.map(\.id), all.map(\.id))
    }

    func testLimitRemovesOldestFiles() async throws {
        let lib = library()
        let old = await insert(lib, box(0.1), age: 100)
        _ = await insert(lib, box(0.5))
        let oldURL = await lib.imageURL(for: try XCTUnwrap(old))
        await lib.enforce(.init(maxItems: 1, maxBytes: 50_000_000, retentionDays: 30))
        let count = await lib.all().count
        XCTAssertEqual(count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldURL.path))
    }

    func testUnknownDiskSizeNeverDeletes() async {
        let lib = library()
        _ = await insert(lib, box(0.2))
        await lib.enforce(.init(maxItems: 10, maxBytes: 0, retentionDays: 30))
        let count = await lib.all().count
        XCTAssertEqual(count, 1)
    }

    func testClearKeepsSavedFiles() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let saved = root.appendingPathComponent("keep.png")
        try Data([1]).write(to: saved)
        let lib = library()
        _ = await insert(lib, box(0.3), saved: saved.path)
        await lib.clear()
        let count = await lib.all().count
        XCTAssertEqual(count, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.path))
    }

    func testLargeImagesAreScaledDown() {
        let scaled = ImageLibrary.scaled(makeImage(width: 8000, height: 100), maximumEdge: ImageLibrary.maximumEdge)
        XCTAssertEqual(scaled.width, ImageLibrary.maximumEdge)
    }

    private func read(_ image: String, in folder: URL) throws -> SavedImageMetadata {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SavedImageMetadata.self,
                                  from: Data(contentsOf: MetadataFileWriter.url(forImage: image, in: folder)))
    }

    func testOneMetadataFilePerImageAndForeignFilePreserved() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("foreign".utf8).write(to: root.appendingPathComponent("a.png.metadaten.json"))
        let writer = MetadataFileWriter()
        var entry = SavedImageMetadata(file: "a.png", capturedAt: Date(), source: .capture, mode: .region,
                                       width: 1, height: 1, format: "png", byteSize: 1, analysis: nil)
        try await writer.write(entry, in: root)
        entry.width = 2
        try await writer.write(entry, in: root)
        entry.file = "a.jpg"
        try await writer.write(entry, in: root)
        XCTAssertEqual(try read("a.png", in: root).width, 2)
        XCTAssertEqual(try read("a.jpg", in: root).file, "a.jpg")
        let preserved = try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.contains(".alt-") }
        XCTAssertEqual(preserved.count, 1, "only the foreign file was moved aside")
    }

    private func service(_ settings: AppSettings, _ lib: ImageLibrary, _ analyzer: CountingAnalyzer) -> LibraryService {
        LibraryService(library: lib, metadata: MetadataFileWriter(), analyzer: analyzer) { settings }
    }

    func testNothingRetainedByDefault() async {
        let lib = library(), analyzer = CountingAnalyzer()
        let s = service(AppSettings(), lib, analyzer)
        s.record(box(0.4), source: .capture, mode: .region, savedURL: nil, date: Date())
        s.record(box(0.6), source: .clipboard, mode: nil, savedURL: nil, date: Date())
        await s.waitUntilIdle()
        let count = await lib.all().count, calls = await analyzer.calls
        XCTAssertEqual(count, 0)
        XCTAssertEqual(calls, 0)
    }

    func testSavedFileAlwaysGetsMetadataAndAnalysis() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("shot.png")
        try Data([1, 2, 3]).write(to: file)
        let lib = library(), analyzer = CountingAnalyzer()
        let s = service(AppSettings(), lib, analyzer) // history off
        s.record(box(0.4), source: .capture, mode: .region, savedURL: file, date: Date())
        await s.waitUntilIdle()
        let entry = try read("shot.png", in: root)
        XCTAssertEqual(entry.byteSize, 3)
        XCTAssertEqual(entry.analysis?.links, ["https://example.com"])
        let count = await lib.all().count
        XCTAssertEqual(count, 0)
    }

    func testClipboardNeedsItsOwnSwitch() async {
        var settings = AppSettings()
        settings.libraryEnabled = true
        let lib = library(), analyzer = CountingAnalyzer()
        let s = service(settings, lib, analyzer)
        s.record(box(0.4), source: .clipboard, mode: nil, savedURL: nil, date: Date())
        s.record(box(0.6), source: .capture, mode: .region, savedURL: nil, date: Date())
        await s.waitUntilIdle()
        let items = await lib.all()
        XCTAssertEqual(items.map(\.source), [.capture])
        XCTAssertNotNil(items.first?.analysis)
    }

    func testAnalysisCanBeTurnedOff() async {
        var settings = AppSettings()
        settings.libraryEnabled = true
        settings.analyzeContent = false
        let lib = library(), analyzer = CountingAnalyzer()
        let s = service(settings, lib, analyzer)
        s.record(box(0.4), source: .capture, mode: .region, savedURL: nil, date: Date())
        await s.waitUntilIdle()
        let calls = await analyzer.calls, count = await lib.all().count
        XCTAssertEqual(calls, 0)
        XCTAssertEqual(count, 1)
    }

    func testClipboardMonitorIgnoresExistingAndOwnContent() throws {
        let board = NSPasteboard(name: NSPasteboard.Name("MacSnipTests-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let png = try ImageEncodingService().encode(makeImage(), format: .png, jpegQuality: 1)
        board.clearContents(); board.setData(png, forType: .png)
        var received = 0
        var own = -1
        let monitor = ClipboardMonitor(pasteboard: board, isOwnChange: { $0 == own }) { _ in received += 1 }
        monitor.setEnabled(true)
        defer { monitor.setEnabled(false) }
        monitor.check()
        XCTAssertEqual(received, 0, "content from before enabling")
        board.clearContents(); board.setData(png, forType: .png)
        monitor.check(); monitor.check()
        XCTAssertEqual(received, 1)
        board.clearContents(); board.setData(png, forType: .png)
        own = board.changeCount
        monitor.check()
        XCTAssertEqual(received, 1)
    }
}
