import XCTest
@testable import MacSnip

final class HardwareParserTests: XCTestCase {
    private let box = RelativeRect(x: 0, y: 0, width: 1, height: 0.05)
    private func parse(_ lines: [String], codes: [DecodedBarcode] = []) -> [InventoryField] {
        HardwareParser.parse(lines: lines.map { TextLine(text: $0, box: box) }, barcodes: codes)
    }
    private func values(_ fields: [InventoryField], _ kind: InventoryKind) -> [String] {
        fields.filter { $0.kind == kind }.map(\.value)
    }

    func testTypicalLabel() {
        let f = parse(["Cisco Systems", "Product Name: Catalyst Switch", "Model No.: C9200L-24T", "P/N: 74-125099-01",
                       "S/N FOC2145X0AB", "MAC: 001A2B3C4D5E", "Input: 100-240 V 50/60 Hz 1.5 A", "EAN 4006381333931",
                       "IP67 Weight 4,2 kg"])
        XCTAssertEqual(values(f, .manufacturer), ["Cisco"])
        XCTAssertEqual(values(f, .productName), ["Catalyst Switch"])
        XCTAssertEqual(values(f, .modelNumber), ["C9200L-24T"])
        XCTAssertEqual(values(f, .partNumber), ["74-125099-01"])
        XCTAssertEqual(values(f, .serialNumber), ["FOC2145X0AB"])
        XCTAssertEqual(values(f, .macAddress), ["00:1A:2B:3C:4D:5E"])
        XCTAssertEqual(values(f, .gtin), ["4006381333931"])
        let specs = f.filter { $0.kind == .specification }.map { "\($0.value) \($0.unit ?? "")" }
        for expected in ["100-240 V", "1.5 A", "4,2 kg", "IP67 "] { XCTAssertTrue(specs.contains(expected), "\(specs)") }
        XCTAssertTrue(f.allSatisfy { $0.provenance == .observed })
    }

    func testAddressesAreNotMeasurements() {
        let f = parse(["MAC: 00:1A:2B:3C:4D:5E", "fe80:12:3V:9"])
        XCTAssertTrue(f.filter { $0.kind == .specification }.isEmpty, "\(f)")
    }

    func testGermanLabelsAndValueOnNextLine() {
        let f = parse(["Seriennummer", "WX1234567", "Art.-Nr.: 100-200", "Modell: FRITZ!Box 7590"])
        XCTAssertEqual(values(f, .serialNumber), ["WX1234567"])
        XCTAssertEqual(values(f, .partNumber), ["100-200"])
        XCTAssertFalse(values(f, .modelNumber).isEmpty)
    }

    func testNoInventionFromOrdinaryText() {
        let f = parse(["Das Meeting beginnt um 10 Uhr.", "Snacks and drinks", "Bestellung 12345678901"])
        XCTAssertTrue(f.filter { $0.kind != .specification }.isEmpty, "\(f)")
    }

    func testMACFormatsAndIMEI() {
        let f = parse(["aa-bb-cc-dd-ee-ff", "aabb.ccdd.ee00", "IMEI: 490154203237518", "IMEI 490154203237519"])
        XCTAssertEqual(values(f, .macAddress), ["AA:BB:CC:DD:EE:FF", "AA:BB:CC:DD:EE:00"])
        XCTAssertEqual(values(f, .imei), ["490154203237518"])
    }

    func testGTINChecksums() {
        for good in ["4006381333931", "036000291452", "96385074", "10012345000017"] { XCTAssertTrue(GTIN.isValid(good), good) }
        for bad in ["4006381333932", "00000000", "123", "40063813339a1"] { XCTAssertFalse(GTIN.isValid(bad), bad) }
        XCTAssertEqual(parse(["EAN: 4006381333932"]).first?.verifiedChecksum, false)
    }

    func testGS1AndCodeContents() {
        XCTAssertEqual(GS1.elements("(01)04006381333931(21)SN123")["21"], "SN123")
        let raw = "010400638133393121ABC123\u{1D}240PART-9"
        XCTAssertEqual(GS1.elements(raw), ["01": "04006381333931", "21": "ABC123", "240": "PART-9"])
        XCTAssertTrue(GS1.elements("0199999999999999").isEmpty)
        XCTAssertEqual(BarcodeReader.classify("WIFI:S:net;P:pw;;", symbology: "QR").content, .wifi)
        XCTAssertEqual(BarcodeReader.classify("https://x.de", symbology: "QR").content, .url)
        XCTAssertEqual(BarcodeReader.classify("036000291452", symbology: "UPCA").valid, true)
        let code = DecodedBarcode(symbology: "DataMatrix", payload: raw, content: .gs1, validChecksum: nil, box: box)
        let f = parse([], codes: [code])
        XCTAssertEqual(f.map(\.provenance), [.barcode, .barcode, .barcode])
        XCTAssertEqual(values(f, .serialNumber), ["ABC123"])
    }

    func testRotationMapsBackToOriginal() {
        let original = RelativeRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        // Where this rectangle lies after rotating the picture clockwise:
        let rotated = [original, RelativeRect(x: 0.7, y: 0.1, width: 0.1, height: 0.3),
                       RelativeRect(x: 0.6, y: 0.7, width: 0.3, height: 0.1),
                       RelativeRect(x: 0.2, y: 0.6, width: 0.1, height: 0.3)]
        for (turns, rect) in rotated.enumerated() {
            let back = rect.unrotated(turns: turns)
            for (a, b) in [(back.x, original.x), (back.y, original.y), (back.width, original.width), (back.height, original.height)] {
                XCTAssertEqual(a, b, accuracy: 1e-9, "turns \(turns)")
            }
        }
    }

    func testOrientationNeedsAClearWinner() {
        XCTAssertEqual(Orientation.choose([10, 11, 0, 0]), 0)
        XCTAssertEqual(Orientation.choose([2, 0, 40, 0]), 2)
        XCTAssertEqual(Orientation.choose([0, 0, 0, 0]), 0)
    }

    func testExportMasksIdentifiersAndNeutralizesFormulas() throws {
        var analysis = OnDeviceImageAnalyzer.combine(content: ExtractedContent(), model: nil, language: "de")
        analysis.title = "=HYPERLINK(\"x\"), Label"
        analysis.advanced = AdvancedAnalysis(features: [.inventory], barcodes: [
            DecodedBarcode(symbology: "QR", payload: "WIFI:S:n;P:geheim123;;", content: .wifi, validChecksum: nil, box: box)],
            inventory: [InventoryField(kind: .serialNumber, value: "FOC2145X0AB", provenance: .observed)])
        let item = ArchivedImage(id: UUID(), date: Date(timeIntervalSince1970: 0), source: .capture, mode: nil, width: 1,
                                 height: 1, imageFile: "", thumbnailFile: "", byteSize: 0, contentHash: "",
                                 savedPath: "/x/label.png", analysis: analysis)
        let masked = String(decoding: InventoryExport.csv(InventoryExport.records([item], includeIdentifiers: false)), as: UTF8.self)
        XCTAssertFalse(masked.contains("FOC2145X0AB") || masked.contains("geheim123"), masked)
        XCTAssertTrue(masked.contains("\"'=HYPERLINK(\"\"x\"\"), Label\""), masked)
        let full = InventoryExport.records([item], includeIdentifiers: true)
        XCTAssertTrue(String(decoding: InventoryExport.csv(full), as: UTF8.self).contains("serialNumber,FOC2145X0AB"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode([InventoryExport.Record].self, from: InventoryExport.json(full)), full)
        XCTAssertEqual(InventoryExport.cell("line\r\nbreak"), "\"line\r\nbreak\"")
    }

    func testSharingDropsIdentifiers() {
        var analysis = OnDeviceImageAnalyzer.combine(content: ExtractedContent(), model: nil, language: "de")
        analysis.advanced = AdvancedAnalysis(features: [.inventory], inventory: [
            InventoryField(kind: .serialNumber, value: "S1", provenance: .observed),
            InventoryField(kind: .modelNumber, value: "M1", provenance: .observed)])
        XCTAssertEqual(SharePackager.shareable(analysis).advanced?.inventory?.map(\.value), ["M1"])
    }

    func testEarlierSchemaStillDecodesAndFeaturesAreAdded() throws {
        let v2 = #"{"features":["scene"],"objects":[],"scene":[],"sensitive":[],"locations":[],"unavailable":[],"interpretation":{"landmarks":[],"logos":[],"locations":[],"context":"c","symbolism":""}}"#
        let old = try JSONDecoder().decode(AdvancedAnalysis.self, from: Data(v2.utf8))
        XCTAssertNil(old.inventory)
        XCTAssertNil(old.interpretation?.products)
        let migrated = SettingsMigrator.decode(Data(#"{"schemaVersion":3,"analysisFeatures":["privacy"]}"#.utf8))
        XCTAssertEqual(migrated.enabledFeatures, [.privacy, .orientation, .barcodes, .inventory, .product])
        let current = SettingsMigrator.decode(Data(#"{"schemaVersion":4,"analysisFeatures":["privacy"]}"#.utf8))
        XCTAssertEqual(current.enabledFeatures, [.privacy])
    }
}
