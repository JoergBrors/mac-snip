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
            .analyze(ImageBox(image: try XCTUnwrap(context.makeImage())), language: "de")
        let description = try XCTUnwrap(analysis.visualDescription)
        print("DESCRIPTION \(description)")
        XCTAssertTrue(description.localizedStandardContains("rot"), description)
        XCTAssertTrue(description.localizedStandardContains("blau"), description)
    }

    func testAppleIntelligenceDescription() async throws {
        guard case .available = AppleIntelligenceDescriber.status else {
            throw XCTSkip("Apple Intelligence unavailable: \(AppleIntelligenceDescriber.status)")
        }
        let analysis = await OnDeviceImageAnalyzer().analyze(try invoice(), language: "de")
        XCTAssertNotEqual(analysis.engine, .vision)
        XCTAssertFalse(analysis.title.isEmpty)
        XCTAssertFalse(analysis.summary.isEmpty)
        let json = XCTAttachment(data: try JSONEncoder().encode(analysis), uniformTypeIdentifier: "public.json")
        json.lifetime = .keepAlways
        add(json)
        print("ANALYSIS engine=\(analysis.engine.rawValue) category=\(analysis.category.rawValue) title=\(analysis.title)")
    }
}
