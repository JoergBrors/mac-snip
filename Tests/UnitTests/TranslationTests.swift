import XCTest
@testable import MacSnip

private struct StubTranslator: TextTranslating {
    var targetLanguages = ["de", "en", "fr"]
    var fails = false
    func translate(_ text: String, into language: String) async throws -> String {
        if fails { throw TranslationError.failed }
        return "\(language): \(text)"
    }
}

final class TranslationTests: XCTestCase {
    func testChunksStayWithinTheLimitAndKeepLines() {
        let text = "one\ntwo\n\nthree"
        XCTAssertEqual(TranslationText.chunks(text, limit: 100), [text])
        let parts = TranslationText.chunks(text, limit: 7)
        XCTAssertTrue(parts.allSatisfy { $0.count <= 7 })
        XCTAssertEqual(parts.joined(separator: "\n"), text)
    }

    func testLongLinesAreSplitWithoutLosingCharacters() {
        let words = TranslationText.chunks("alpha beta gamma delta", limit: 11)
        XCTAssertEqual(words, ["alpha beta", "gamma delta"])
        let unbroken = String(repeating: "x", count: 25)
        XCTAssertEqual(TranslationText.chunks(unbroken, limit: 10).joined(), unbroken)
    }

    func testTargetLanguageFallsBack() {
        let available = ["de", "en", "fr"]
        XCTAssertEqual(TranslationText.target(preferred: "fr", interface: "de", available: available), "fr")
        XCTAssertEqual(TranslationText.target(preferred: "", interface: "de", available: available), "de")
        XCTAssertEqual(TranslationText.target(preferred: "xx", interface: "yy", available: available), "en")
    }

    @MainActor
    func testTranslationRunsOnRequestAndIsClearedByANewResult() async {
        let image = TestImages.pixel
        let model = AnalysisModel(translator: StubTranslator())
        _ = model.begin(image, content: .text("Hallo"))
        XCTAssertEqual(model.translation, .idle)
        await model.translate(into: "en")?.value
        XCTAssertEqual(model.translation, .done("en: Hallo"))
        let stale = model.translate(into: "fr")
        _ = model.begin(image, content: .recognizing)
        await stale?.value
        XCTAssertEqual(model.translation, .idle)
        XCTAssertNil(model.translate(into: "en"), "nothing to translate yet")
    }

    @MainActor
    func testFailedTranslationIsReported() async {
        let model = AnalysisModel(translator: StubTranslator(fails: true))
        _ = model.begin(TestImages.pixel, content: .text("Hallo"))
        await model.translate(into: "en")?.value
        XCTAssertEqual(model.translation, .failed)
    }
}

private enum TestImages {
    static var pixel: CGImage {
        CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    }
}
