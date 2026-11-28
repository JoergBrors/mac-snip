import AppKit
import XCTest
@testable import MacSnip

final class SmartSearchTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func item(_ title: String, text: String = "", tags: [String] = [], daysAgo: Double = 0) -> ArchivedImage {
        var a = OnDeviceImageAnalyzer.combine(content: ExtractedContent(text: text), model: nil, language: "de")
        a.title = title
        a.summary = ""
        a.tags = tags
        return ArchivedImage(id: UUID(), date: now.addingTimeInterval(-daysAgo * 86_400), source: .capture, mode: nil,
                             width: 1, height: 1, imageFile: "a", thumbnailFile: "b", byteSize: 1,
                             contentHash: UUID().uuidString, savedPath: nil, analysis: a)
    }

    private func titles(_ items: [ArchivedImage], _ query: String,
                        similarity: SmartSearch.Similarity = { _, _ in nil }) -> [String] {
        SmartSearch.rank(items, query: query, now: now, similarity: similarity).compactMap { $0.analysis?.title }
    }

    func testTitleRanksAboveText() {
        let items = [item("Notiz", text: "die Rechnung liegt bei"), item("Rechnung Müller", daysAgo: 3)]
        XCTAssertEqual(titles(items, "rechnung"), ["Rechnung Müller", "Notiz"])
    }

    func testAllWordsRequiredIgnoringFillWordsAccentsAndCase() {
        let items = [item("Rechnung Müller"), item("Rechnung Meier")]
        XCTAssertEqual(titles(items, "Zeige die RECHNUNG von muller"), ["Rechnung Müller"])
    }

    func testSimilarMeaningFindsTitleAndTagsOnly() {
        let items = [item("Fehlermeldung", tags: ["absturz"]), item("Urlaub", text: "absturz")]
        let found = titles(items, "crash") { a, b in a == "crash" && b == "absturz" ? 0.8 : 0.1 }
        XCTAssertEqual(found, ["Fehlermeldung"])
    }

    func testTodayAndYesterday() {
        let items = [item("Heute"), item("Gestern", daysAgo: 1), item("Alt", daysAgo: 9)]
        XCTAssertEqual(titles(items, "heute"), ["Heute"])
        XCTAssertEqual(titles(items, "yesterday"), ["Gestern"])
    }

    func testEmptyQueryIsNewestFirst() {
        XCTAssertEqual(titles([item("b", daysAgo: 2), item("a")], "  "), ["a", "b"])
    }

    @MainActor func testClipboardImageOnDemandSkipsConcealedContent() throws {
        let board = NSPasteboard(name: NSPasteboard.Name("MacSnipTests-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let png = try ImageEncodingService().encode(makeImage(), format: .png, jpegQuality: 1)
        board.clearContents()
        board.setData(png, forType: .png)
        XCTAssertNotNil(ClipboardMonitor.image(from: board)?.image)
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        XCTAssertNil(ClipboardMonitor.image(from: board))
        board.clearContents()
        board.setString("text", forType: .string)
        XCTAssertNil(ClipboardMonitor.image(from: board))
    }
}
