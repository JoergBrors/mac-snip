import XCTest
@testable import MacSnip

/// Uses the real on-device model; skipped where it is not available.
final class LiveTranslationTests: XCTestCase {
    func testAppleIntelligenceTranslatesEnglishIntoGerman() async throws {
        let translator = AppleIntelligenceTranslator()
        try XCTSkipUnless(translator.targetLanguages.contains("de"), "On-device model not available")
        let result = try await translator.translate("The window is open.\nPlease close the door.", into: "de")
        XCTAssertTrue(result.contains("Fenster"), result)
        XCTAssertTrue(result.contains("Tür"), result)
    }
}
