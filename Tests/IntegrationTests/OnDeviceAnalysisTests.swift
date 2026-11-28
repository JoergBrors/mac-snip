import AppKit
import XCTest
@testable import MacSnip

/// Real on-device text recognition; the language model part runs only where Apple Intelligence is available.
@MainActor
final class OnDeviceAnalysisTests: XCTestCase {
    private func invoice() throws -> ImageBox {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 900, height: 420, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 900, height: 420).fill()
        ("Rechnung Nr. 4711\nMusterfirma GmbH\nGesamtbetrag: 249,90 EUR\nwww.example.com" as NSString).draw(
            in: NSRect(x: 40, y: 40, width: 820, height: 340),
            withAttributes: [.font: NSFont.systemFont(ofSize: 40), .foregroundColor: NSColor.black])
        return ImageBox(image: try XCTUnwrap(context.makeImage()))
    }

    func testTextOnlyRecognition() throws {
        VisionExtractor.warmUp()
        let text = VisionExtractor.recognizeText(try invoice().image)
        try XCTSkipIf(text.isEmpty && ProcessInfo.processInfo.environment["MACSNIP_CI"] == "1",
                      "text recognition is unavailable on this CI machine")
        XCTAssertTrue(text.contains("4711"), text)
    }

    func testTextRecognition() throws {
        let content = VisionExtractor.extract(try invoice().image)
        // Virtual CI machines may be unable to load Apple's recognition model. Elsewhere an empty result fails.
        try XCTSkipIf(content.text.isEmpty && ProcessInfo.processInfo.environment["MACSNIP_CI"] == "1",
                      "text recognition is unavailable on this CI machine")
        XCTAssertTrue(content.text.contains("4711"), content.text)
        XCTAssertFalse(TextEntities.detect(in: content.text).links.isEmpty, content.text)
    }

    /// A picture without any text: the description has to come from looking at it.
    func testAppleIntelligenceDescribesAPictureWithoutText() async throws {
        guard case .available(vision: true) = AppleIntelligenceDescriber.status else {
            throw XCTSkip("no on-device model with image input")
        }
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 640, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
        context.setFillColor(CGColor(srgbRed: 0.9, green: 0.05, blue: 0.05, alpha: 1))
        context.fillEllipse(in: CGRect(x: 70, y: 140, width: 220, height: 220))
        context.setFillColor(CGColor(srgbRed: 0.05, green: 0.2, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 360, y: 140, width: 220, height: 220))
        let analysis = await OnDeviceImageAnalyzer()
            .analyze(ImageBox(image: try XCTUnwrap(context.makeImage())), request: AnalysisRequest(language: "de"))
        let description = try XCTUnwrap(analysis.visualDescription)
        print("DESCRIPTION \(description)")
        XCTAssertTrue(description.localizedStandardContains("rot"), description)
        XCTAssertTrue(description.localizedStandardContains("blau"), description)
    }

    func testAppleIntelligenceDescription() async throws {
        guard case .available = AppleIntelligenceDescriber.status else {
            throw XCTSkip("Apple Intelligence unavailable: \(AppleIntelligenceDescriber.status)")
        }
        let analysis = await OnDeviceImageAnalyzer().analyze(try invoice(), request: AnalysisRequest(language: "de"))
        XCTAssertNotEqual(analysis.engine, .vision)
        XCTAssertFalse(analysis.title.isEmpty)
        XCTAssertFalse(analysis.summary.isEmpty)
        let json = XCTAttachment(data: try JSONEncoder().encode(analysis), uniformTypeIdentifier: "public.json")
        json.lifetime = .keepAlways
        add(json)
        print("ANALYSIS engine=\(analysis.engine.rawValue) category=\(analysis.category.rawValue) title=\(analysis.title)")
    }
}

/// Real Vision and model runs on synthetic pictures (no photographs, no people, no landmarks).
@MainActor
final class AdvancedOnDeviceTests: XCTestCase {
    private var isCI: Bool { ProcessInfo.processInfo.environment["MACSNIP_CI"] == "1" }

    private func card(_ text: String) throws -> ImageBox {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 1000, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 1000, height: 500).fill()
        (text as NSString).draw(in: NSRect(x: 60, y: 60, width: 880, height: 380), withAttributes: [
            .font: NSFont.systemFont(ofSize: 38), .foregroundColor: NSColor.black])
        return ImageBox(image: try XCTUnwrap(context.makeImage()))
    }

    /// Regression: classifying a crop of a decoded PNG or TIFF crashed the app (reads past the ImageIO buffer).
    func testObjectCropsOfDecodedImagesDoNotCrash() throws {
        let encoder = ImageEncodingService()
        let picture = makeImage(width: 1280, height: 960)
        for format in [ImageFormat.png, .tiff] {
            let data = try encoder.encode(picture, format: format, jpegQuality: 1)
            for origin in [0.001, 0.26, 0.5, 0.7, 0.86] {
                let decoded = try XCTUnwrap(ImageBox.decode(data)).image
                let box = RelativeRect(x: origin, y: origin, width: 1, height: 1)
                let crop = try XCTUnwrap(VisionDetectors.crop(decoded, box))
                _ = VisionDetectors.scene(crop)
            }
            _ = VisionDetectors.objects(try XCTUnwrap(ImageBox.decode(data)).image)
        }
    }

    func testRealPrivacyDetectionAndAnonymization() throws {
        let image = try card("Kontakt: max@example.com\nIBAN DE89 3704 0044 0532 0130 00\nÖffentlicher Hinweis")
        let findings = AdvancedAnalyzer.sensitive(image.image, lines: VisionDetectors.textLines(image.image))
        try XCTSkipIf(findings.isEmpty && isCI, "text recognition is unavailable on this CI machine")
        XCTAssertTrue(Set(findings.map(\.kind)).isSuperset(of: [.email, .iban]), "\(findings)")
        XCTAssertFalse(findings.contains { $0.kind == .face })
        let redacted = try Redactor.redact(image.image, findings: findings)
        let after = VisionExtractor.recognizeText(redacted)
        XCTAssertFalse(after.contains("example.com") || after.contains("3704"), after)
        XCTAssertTrue(after.contains("Hinweis"), after)
        record(redacted, "anonymized-sample")
    }

    func testModelDoesNotInventLandmarksOrLogos() async throws {
        guard case .available(vision: true) = AppleIntelligenceDescriber.status else {
            throw XCTSkip("no on-device model with image input")
        }
        let image = try card("Einkaufsliste\nMilch\nBrot\nÄpfel")
        let result = await AdvancedAnalyzer().analyze(image, features: Set(AnalysisFeature.allCases), language: "de")
        let interpretation = result?.interpretation
        print("INTERPRETATION \(String(describing: interpretation)) unavailable=\(result?.unavailable ?? [])")
        print("SCENE \(result?.scene.map(\.label) ?? []) OBJECTS \(result?.objects.map(\.label) ?? [])")
        XCTAssertEqual(result?.unavailable, [])
        XCTAssertEqual(interpretation?.landmarks ?? [], [])
        XCTAssertEqual(interpretation?.logos ?? [], [])
        XCTAssertFalse((interpretation?.descriptionDE ?? "").isEmpty)
        XCTAssertFalse((interpretation?.descriptionEN ?? "").isEmpty)
        XCTAssertTrue(result?.sensitive.isEmpty ?? false)
    }
}
