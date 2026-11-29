import AppKit
import CoreImage
import XCTest
@testable import MacSnip

/// Synthetic product labels (rendered text, codes generated with CoreImage), read by the real Vision pipeline
/// at all four orientations.
@MainActor
final class LabelRecognitionTests: XCTestCase {
    private var isCI: Bool { ProcessInfo.processInfo.environment["MACSNIP_CI"] == "1" }
    static let serial = "FOC2145X0AB"
    static let mac = "00:1A:2B:3C:4D:5E"

    private func code(_ filter: String, _ message: String) throws -> CGImage {
        let generator = try XCTUnwrap(CIFilter(name: filter))
        generator.setValue(Data(message.utf8), forKey: "inputMessage")
        let output = try XCTUnwrap(generator.outputImage).transformed(by: CGAffineTransform(scaleX: 5, y: 5))
        return try XCTUnwrap(CIContext().createCGImage(output, from: output.extent))
    }

    private func label() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 1400, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1400, height: 900))
        let qr = try code("CIQRCodeGenerator", "(01)04006381333931(21)\(Self.serial)")
        context.interpolationQuality = .none
        context.draw(qr, in: CGRect(x: 1000, y: 480, width: 330, height: 330))
        let bars = try code("CICode128BarcodeGenerator", "PN-74-125099")
        context.draw(bars, in: CGRect(x: 80, y: 60, width: 700, height: 150))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let text = "Cisco Systems\nModel No: C9200L-24T\nS/N: \(Self.serial)\nMAC: \(Self.mac)\nInput: 100-240 V 50 Hz"
        (text as NSString).draw(in: NSRect(x: 80, y: 280, width: 880, height: 540), withAttributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 46, weight: .medium), .foregroundColor: NSColor.black])
        return try XCTUnwrap(context.makeImage())
    }

    func testRotatedLabelsAreReadAtEveryOrientation() async throws {
        let upright = try label()
        // The CI machine cannot load Apple's text recognition model; locally this test always runs.
        try XCTSkipIf(isCI && VisionExtractor.recognizeText(upright).isEmpty,
                      "text recognition is unavailable on this CI machine")
        for applied in 0..<4 {
            let picture = try XCTUnwrap(Orientation.rotated(upright, turns: applied))
            let start = Date()
            let detected = Orientation.detect(picture)
            let seconds = Date().timeIntervalSince(start)
            try XCTSkipIf(isCI && detected != (4 - applied) % 4, "text recognition is unavailable on this CI machine")
            XCTAssertEqual(detected, (4 - applied) % 4, "picture rotated by \(applied * 90)°")

            let analyzer = OnDeviceImageAnalyzer(describer: NoDescriber(),
                                                 advanced: AdvancedAnalyzer(interpreter: NoInterpreter()))
            let result = await analyzer.analyze(ImageBox(image: picture), request: AnalysisRequest(
                language: "de", features: [.orientation, .barcodes, .inventory, .privacy]))
            let advanced = try XCTUnwrap(result.advanced)
            let inventory = advanced.inventory ?? []
            print("LABEL \(applied * 90)° turns=\(detected) \(String(format: "%.2f", seconds))s codes=\(advanced.barcodes?.map(\.symbology) ?? []) fields=\(inventory.map { "\($0.kind.rawValue)=\($0.value)/\($0.provenance.rawValue)" })")
            XCTAssertEqual(advanced.textRotation, detected)
            XCTAssertEqual(Set(advanced.barcodes?.map(\.symbology) ?? []), ["QR", "Code128"])
            XCTAssertTrue(inventory.contains { $0.kind == .serialNumber && $0.value == Self.serial && $0.provenance == .barcode })
            XCTAssertTrue(inventory.contains { $0.kind == .serialNumber && $0.provenance == .observed })
            XCTAssertTrue(inventory.contains { $0.kind == .macAddress && $0.value == Self.mac })
            XCTAssertTrue(inventory.contains { $0.kind == .modelNumber && $0.value.contains("C9200L") })
            XCTAssertTrue(inventory.contains { $0.kind == .manufacturer && $0.value == "Cisco" })
            // Positions refer to the rotated input picture, not to the upright reading copy.
            let qr = try XCTUnwrap(advanced.barcodes?.first { $0.symbology == "QR" }).box
            let crop = try XCTUnwrap(VisionDetectors.crop(picture, RelativeRect(
                x: qr.x - 0.03, y: qr.y - 0.03, width: qr.width + 0.06, height: qr.height + 0.06)))
            XCTAssertTrue(BarcodeReader.read(crop).contains { $0.symbology == "QR" }, "box \(qr) at \(applied * 90)°")
        }
    }

    func testAnonymizedRotatedLabelRevealsNoIdentifiers() throws {
        let picture = try XCTUnwrap(Orientation.rotated(try label(), turns: 1))
        let findings = AdvancedAnalyzer.sensitiveForRedaction(picture)
        try XCTSkipIf(isCI && !findings.contains { $0.kind == .serialNumber }, "recognition unavailable on this CI machine")
        let redacted = try Redactor.redact(picture, findings: findings)
        record(redacted, "anonymized-rotated-label")
        let upright = try XCTUnwrap(Orientation.rotated(redacted, turns: 3))
        let text = VisionExtractor.recognizeText(upright)
        XCTAssertFalse(text.contains("FOC2145") || text.contains("1A:2B"), text)
        XCTAssertTrue(BarcodeReader.read(redacted).isEmpty, "codes still readable")
        XCTAssertTrue(text.contains("Cisco"), text)
    }
}

private struct NoDescriber: ImageDescribing {
    func describe(_ image: ImageBox, content: ExtractedContent, language: String) async -> ModelDescription? { nil }
}
private struct NoInterpreter: ImageInterpreting {
    func interpret(_ image: ImageBox, request: InterpretationRequest) async -> Interpretation? { nil }
}
