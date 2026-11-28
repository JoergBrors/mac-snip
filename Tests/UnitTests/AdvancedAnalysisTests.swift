import AppKit
import ImageIO
import XCTest
@testable import MacSnip

private actor SpyInterpreter: ImageInterpreting {
    var requests: [InterpretationRequest] = []
    var answer: Interpretation?
    init(_ answer: Interpretation?) { self.answer = answer }
    func interpret(_ image: ImageBox, request: InterpretationRequest) async -> Interpretation? {
        requests.append(request)
        return answer
    }
}

final class SensitiveDetectorTests: XCTestCase {
    private func kinds(_ line: String) -> [SensitiveKind] { SensitiveDetector.matches(in: line).map(\.kind) }

    func testTypicalFormats() {
        XCTAssertEqual(kinds("Mail: max@example.com"), [.email])
        XCTAssertTrue(kinds("IBAN DE89 3704 0044 0532 0130 00").contains(.iban))
        XCTAssertTrue(kinds("Karte 4111 1111 1111 1111").contains(.creditCard))
        XCTAssertTrue(kinds("Passwort: geheim123").contains(.secret))
        XCTAssertTrue(kinds("token = ghp_abcdefghijklmnopqrstuvwxyz0123").contains(.secret))
        XCTAssertTrue(kinds("Fahrzeug M-AB 1234").contains(.licensePlate))
        XCTAssertTrue(kinds("Tel. +49 30 1234567").contains(.phone))
    }

    func testChecksumsRejectLookalikes() {
        XCTAssertFalse(SensitiveDetector.isValidIBAN("DE89370400440532013001"))
        XCTAssertFalse(SensitiveDetector.passesLuhn("4111 1111 1111 1112"))
        XCTAssertFalse(SensitiveDetector.passesLuhn("0000 0000 0000 0000"))
        XCTAssertTrue(kinds("Ein ganz normaler Satz ohne Daten.").isEmpty)
    }

    func testOnlyMaskedExcerptsAreKept() {
        XCTAssertEqual(SensitiveDetector.mask("abc"), "•••")
        let finding = SensitiveDetector.findings(in: [TextLine(text: "max.mustermann@example.com",
                                                               box: RelativeRect(x: 0, y: 0, width: 1, height: 0.1))])[0]
        XCTAssertFalse(finding.masked.contains("mustermann"))
        XCTAssertTrue(finding.masked.hasPrefix("ma") && finding.masked.hasSuffix("om"))
    }
}

final class MetadataAndRedactionTests: XCTestCase {
    private func jpeg(properties: [CFString: Any]) throws -> Data {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, makeImage(width: 40, height: 20), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    func testReadsExifGPSAndIPTC() throws {
        let data = try jpeg(properties: [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "Hallo"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 33.5, kCGImagePropertyGPSLatitudeRef: "S",
                                            kCGImagePropertyGPSLongitude: 70.25, kCGImagePropertyGPSLongitudeRef: "W"],
            kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCObjectName: "Titel"],
        ])
        let metadata = try XCTUnwrap(MetadataInspector.inspect(data))
        XCTAssertEqual(metadata.gps, Coordinate(latitude: -33.5, longitude: -70.25))
        XCTAssertTrue(Set(metadata.entries.map(\.group)).isSuperset(of: ["EXIF", "GPS", "IPTC"]))
        XCTAssertTrue(metadata.entries.contains { $0.value == "Hallo" })
        XCTAssertNil(MetadataInspector.inspect(Data("no image".utf8)))
    }

    func testOrientationIsApplied() throws {
        let box = try XCTUnwrap(ImageBox.decode(try jpeg(properties: [kCGImagePropertyOrientation: 6])))
        XCTAssertEqual(box.image.width, 20)
        XCTAssertEqual(box.image.height, 40)
    }

    func testRedactionIsOpaqueAndLocal() throws {
        let image = makeImage(width: 200, height: 100, gray: 1)
        let finding = SensitiveFinding(kind: .email, masked: "",
                                       box: RelativeRect(x: 0.1, y: 0.1, width: 0.3, height: 0.2))
        let result = NSBitmapImageRep(cgImage: try Redactor.redact(image, findings: [finding]))
        XCTAssertLessThan(result.colorAt(x: 40, y: 20)!.redComponent, 0.01)   // inside, top left origin
        XCTAssertGreaterThan(result.colorAt(x: 40, y: 80)!.redComponent, 0.99) // the mirrored spot is untouched
        XCTAssertGreaterThan(result.colorAt(x: 150, y: 20)!.redComponent, 0.99)
    }

    func testPaddingFollowsLineThickness() throws {
        for (box, horizontal) in [(RelativeRect(x: 0.1, y: 0.4, width: 0.8, height: 0.05), true),
                                  (RelativeRect(x: 0.4, y: 0.1, width: 0.05, height: 0.8), false)] {
            let rect = try XCTUnwrap(Redactor.padded(SensitiveFinding(kind: .serialNumber, masked: "", box: box),
                                                     imageWidth: 1000, imageHeight: 1000))
            XCTAssertEqual(horizontal ? rect.width : rect.height, 820, accuracy: 2)
            XCTAssertEqual(horizontal ? rect.height : rect.width, 70, accuracy: 2)
        }
    }

    func testVisionCoordinatesAreFlipped() {
        let box = RelativeRect(vision: CGRect(x: 0.1, y: 0.7, width: 0.2, height: 0.2))
        XCTAssertEqual(box.y, 0.1, accuracy: 0.0001)
    }
}

@MainActor
final class AdvancedAnalyzerTests: XCTestCase {
    private let image = ImageBox(image: makeImage(width: 64, height: 64), metadata: FileMetadata(
        entries: [MetadataEntry(group: "GPS", key: "Latitude", value: "52.5")],
        gps: Coordinate(latitude: 52.5, longitude: 13.4)))
    private let guess = Interpretation(landmarks: [Assumption(name: "Turm", reason: "Form")],
                                       logos: [], locations: [Assumption(name: "Berlin", reason: "Turm")],
                                       context: "Stadtansicht")

    func testDisabledFeaturesProduceAndAskNothing() async {
        let spy = SpyInterpreter(guess)
        let none = await AdvancedAnalyzer(interpreter: spy).analyze(image, features: [], language: "de")
        XCTAssertNil(none)
        let result = await AdvancedAnalyzer(interpreter: spy).analyze(image, features: [.scene], language: "de")
        XCTAssertNil(result?.fileMetadata)
        XCTAssertTrue(result?.locations.isEmpty ?? false)
        let calls = await spy.requests.count
        XCTAssertEqual(calls, 0)
    }

    func testProvenanceOfLocationHints() async {
        let spy = SpyInterpreter(guess)
        let result = await AdvancedAnalyzer(interpreter: spy)
            .analyze(image, features: [.location, .metadata, .landmarks], language: "de")
        XCTAssertEqual(result?.locations.map(\.provenance), [.metadata, .assumption])
        XCTAssertEqual(result?.locations.first?.place, "52.50000, 13.40000")
        XCTAssertEqual(result?.interpretation?.landmarks.first?.name, "Turm")
        let asked = await spy.requests.first?.features
        XCTAssertEqual(asked, [.location, .landmarks])
    }

    func testWithoutModelTheFeaturesAreReportedUnavailable() async {
        let result = await AdvancedAnalyzer(interpreter: SpyInterpreter(nil))
            .analyze(image, features: [.logos, .context, .metadata], language: "en")
        XCTAssertEqual(result?.unavailable, [.logos, .context])
        XCTAssertNil(result?.interpretation)
        XCTAssertNotNil(result?.fileMetadata)
    }

    func testOldFilesStillDecodeAndNewOnesRoundTrip() throws {
        var analysis = OnDeviceImageAnalyzer.combine(content: ExtractedContent(text: "x"), model: nil, language: "de")
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(analysis)) as? [String: Any])
        XCTAssertNil(old["advanced"], "absent when there is nothing to add")
        old.removeValue(forKey: "advanced")
        let decoded = try decoder.decode(ImageAnalysis.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(decoded.advanced)
        analysis.advanced = AdvancedAnalysis(features: [.scene], scene: [SceneLabel(label: "sky", confidence: 0.9)],
                                             interpretation: guess)
        XCTAssertEqual(try decoder.decode(ImageAnalysis.self, from: encoder.encode(analysis)), analysis)
        let v1 = #"{"schemaVersion":1,"generator":"MacSnip","file":"a.png","capturedAt":0,"source":"capture","width":1,"height":1,"format":"png","byteSize":1}"#
        XCTAssertEqual(try decoder.decode(SavedImageMetadata.self, from: Data(v1.utf8)).schemaVersion, 1)
    }

    func testSharedPackageDataHasNoLocationOrFileMetadata() {
        var analysis = OnDeviceImageAnalyzer.combine(content: ExtractedContent(), model: nil, language: "de")
        analysis.advanced = AdvancedAnalysis(
            features: [.location], locations: [LocationHint(place: "52.5, 13.4", basis: "GPS", provenance: .metadata)],
            interpretation: guess, fileMetadata: image.metadata)
        let shared = SharePackager.shareable(analysis)
        XCTAssertNil(shared.advanced?.fileMetadata)
        XCTAssertTrue(shared.advanced?.locations.isEmpty ?? false)
        XCTAssertTrue(shared.advanced?.interpretation?.locations.isEmpty ?? false)
        let text = SharePackager.descriptionText(analysis)
        XCTAssertTrue(text.contains(L10n.t("provenance.assumption", in: "de") + ": Turm"), text)
        XCTAssertFalse(text.contains("52.5") || text.contains("Berlin"), text)
    }

    func testTraitsAndSearch() {
        var analysis = OnDeviceImageAnalyzer.combine(content: ExtractedContent(), model: nil, language: "de")
        analysis.advanced = AdvancedAnalysis(features: [.landmarks], interpretation: guess)
        XCTAssertTrue(AnalysisTrait.landmark.applies(to: analysis.advanced))
        XCTAssertFalse(AnalysisTrait.logo.applies(to: analysis.advanced))
        XCTAssertFalse(AnalysisTrait.faces.applies(to: nil))
        let item = ArchivedImage(id: UUID(), date: Date(), source: .capture, mode: nil, width: 1, height: 1,
                                 imageFile: "a", thumbnailFile: "b", byteSize: 1, contentHash: "h", savedPath: nil,
                                 analysis: analysis)
        XCTAssertEqual(SmartSearch.rank([item], query: "turm") { _, _ in nil }.count, 1)
    }

    func testSettingsDefaultsAndStorage() throws {
        XCTAssertEqual(AppSettings().enabledFeatures, AnalysisFeature.defaults)
        XCTAssertFalse(AppSettings().enabledFeatures.contains(.location))
        var s = AppSettings()
        s.analysisFeatures = ["privacy", "unknown"]
        let loaded = SettingsMigrator.decode(try JSONEncoder().encode(s))
        XCTAssertEqual(loaded.enabledFeatures, [.privacy])
        let old = SettingsMigrator.decode(Data(#"{"schemaVersion":3,"analyzeContent":false}"#.utf8))
        XCTAssertEqual(old.enabledFeatures, AnalysisFeature.defaults)
        XCTAssertFalse(old.analyzeContent)
    }
}
