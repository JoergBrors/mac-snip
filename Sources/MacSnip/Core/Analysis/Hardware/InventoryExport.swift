import Foundation

/// JSON and CSV export of analyzed images.
enum InventoryExport {
    struct Record: Codable, Equatable, Sendable {
        var id: String
        var date: Date
        var file: String
        var title: String
        var inventory: [InventoryField]
        var barcodes: [DecodedBarcode]
        var products: [Assumption]
    }

    static func records(_ items: [ArchivedImage], includeIdentifiers: Bool) -> [Record] {
        items.map { item in
            let advanced = item.analysis?.advanced
            var inventory = advanced?.inventory ?? []
            var barcodes = advanced?.barcodes ?? []
            if !includeIdentifiers {
                inventory = inventory.map { field in
                    var f = field
                    if f.kind.isIdentifier { f.value = SensitiveDetector.mask(f.value) }
                    return f
                }
                // Anything but a product number may encode an identifier or a password.
                barcodes = barcodes.map { code in
                    var c = code
                    if c.content != .gtin { c.payload = SensitiveDetector.mask(c.payload) }
                    return c
                }
            }
            return Record(id: item.id.uuidString, date: item.date,
                          file: item.savedPath.map { ($0 as NSString).lastPathComponent } ?? "",
                          title: item.analysis?.title ?? "", inventory: inventory, barcodes: barcodes,
                          products: advanced?.interpretation?.products ?? [])
        }
    }

    static func json(_ records: [Record]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(records)
    }

    static let header = ["image_id", "date", "file", "title", "type", "value", "unit", "source", "checksum_valid"]

    /// One row per value. RFC 4180 quoting; cells that a spreadsheet would run as a formula are neutralized.
    static func csv(_ records: [Record]) -> Data {
        let formatter = ISO8601DateFormatter()
        var rows = [header]
        for r in records {
            let start = [r.id, formatter.string(from: r.date), r.file, r.title]
            rows += r.inventory.map {
                start + [$0.kind.rawValue, $0.value, $0.unit ?? "", $0.provenance.rawValue,
                         $0.verifiedChecksum.map(String.init) ?? ""]
            }
            rows += r.barcodes.map {
                start + ["barcode_" + $0.symbology, $0.payload, "", Provenance.barcode.rawValue,
                         $0.validChecksum.map(String.init) ?? ""]
            }
            rows += r.products.map { start + ["product", $0.name, "", Provenance.assumption.rawValue, ""] }
        }
        let text = rows.map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        return Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8) // BOM so that Excel reads UTF-8
    }

    static func cell(_ value: String) -> String {
        var v = value
        if let first = v.first, "=+-@\t\r".contains(first) { v = "'" + v }
        if v.contains(where: { ",\"\r\n".contains($0) }) || v.contains("\r\n") {
            v = "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return v
    }
}
