import Foundation

enum InventoryKind: String, Codable, CaseIterable, Sendable {
    case manufacturer, productName, modelNumber, partNumber, serialNumber, gtin, macAddress, imei, specification
    var titleKey: String { "inventory.\(rawValue)" }
    /// Identifies one particular device.
    var isIdentifier: Bool { [.serialNumber, .macAddress, .imei].contains(self) }
}

/// One extracted value with its source. `specification` values carry a unit.
struct InventoryField: Codable, Equatable, Hashable, Sendable {
    var kind: InventoryKind
    var value: String
    var unit: String? = nil
    var provenance: Provenance
    var box: RelativeRect? = nil
    /// GTIN only: whether the check digit is correct.
    var verifiedChecksum: Bool? = nil
}

/// Extracts hardware data from recognized text and decoded codes. Pattern based: it finds labelled values and
/// well-defined formats and can miss or misread; nothing is verified against a vendor.
enum HardwareParser {
    static let manufacturers = [
        "Acer", "Apple", "Aruba", "ASUS", "AVM", "Axis", "Brother", "Canon", "Cisco", "D-Link", "Dell", "Epson",
        "Fortinet", "Fujitsu", "Gigabyte", "Hewlett Packard Enterprise", "HPE", "HP", "Huawei", "IBM", "Intel",
        "Juniper", "Kingston", "Kyocera", "Lancom", "Lenovo", "LG", "Logitech", "MikroTik", "Microsoft", "MSI",
        "Netgear", "NVIDIA", "Panasonic", "Philips", "QNAP", "Raspberry Pi", "Ricoh", "Samsung", "SanDisk",
        "Seagate", "Siemens", "Sony", "Supermicro", "Synology", "Toshiba", "TP-Link", "Ubiquiti", "Western Digital",
        "Xerox", "Zebra", "Zyxel", "AMD",
    ]

    private static let labels: [(InventoryKind, String)] = [
        (.serialNumber, #"(?:serial\s*(?:no\.?|number|#)?|seriennummer|serien-?nr\.?|ser\.?\s*-?\s*(?:no|nr)\.?|s\s*/\s*n|\bsn\b)"#),
        (.partNumber, #"(?:part\s*(?:no\.?|number|#)|teile-?(?:nr\.?|nummer)|artikel-?(?:nr\.?|nummer)|art\.?\s*-?\s*nr\.?|p\s*/\s*n|\bpn\b|\bsku\b)"#),
        (.modelNumber, #"(?:model\s*(?:no\.?|number|name|#)?|modell(?:-?(?:nr\.?|nummer))?|m\s*/\s*n)"#),
        (.productName, #"(?:product\s*(?:name)?|produkt(?:name|bezeichnung)?)"#),
        (.manufacturer, #"(?:manufacturer|hersteller|mfr\.?)"#),
    ]

    static let units = #"(?:mAh|Wh|VA|kVA|V(?:AC|DC)?|mA|A|kW|W|GHz|MHz|kHz|Hz|TB|GB|MB|Gbit/s|Mbit/s|Gbps|Mbps|kg|mg|g|mm|cm|m|inch|°C|°F|dBm|dB|rpm|lm|DPI|dpi)"#

    static func parse(lines: [TextLine], barcodes: [DecodedBarcode]) -> [InventoryField] {
        var fields: [InventoryField] = []
        for (index, line) in lines.enumerated() {
            let text = line.text
            for (kind, label) in labels {
                // Label, separator, value - or the value on the following line.
                guard let tail = firstMatch(#"(?i)(?<![A-Za-z])"# + label + #"(?![A-Za-z])\s*[:#.=]?\s*(.*)$"#, text) else { continue }
                var value = tail.trimmingCharacters(in: .whitespaces)
                var box = line.box
                if value.isEmpty, index + 1 < lines.count {
                    value = lines[index + 1].text.trimmingCharacters(in: .whitespaces)
                    box = lines[index + 1].box
                }
                if let cleaned = clean(value, for: kind) {
                    fields.append(InventoryField(kind: kind, value: cleaned, provenance: .observed, box: box))
                }
            }
            for mac in allMatches(#"(?i)(?<![0-9A-F:.-])((?:[0-9A-F]{2}[:-]){5}[0-9A-F]{2}|(?:[0-9A-F]{4}\.){2}[0-9A-F]{4})(?![0-9A-F:.-])"#, text) {
                fields.append(InventoryField(kind: .macAddress, value: normalizedMAC(mac), provenance: .observed, box: line.box))
            }
            if let compact = firstMatch(#"(?i)\bMAC(?:\s*(?:address|adresse|id))?\s*[:=]?\s*([0-9A-F]{12})\b"#, text) {
                fields.append(InventoryField(kind: .macAddress, value: normalizedMAC(compact), provenance: .observed, box: line.box))
            }
            if let imei = firstMatch(#"(?i)\bIMEI\d?\s*[:=]?\s*(\d[\d ]{13,18}\d)"#, text)?.filter(\.isNumber),
               imei.count == 15, SensitiveDetector.passesLuhn(imei) {
                fields.append(InventoryField(kind: .imei, value: imei, provenance: .observed, box: line.box))
            }
            // Product numbers: labelled, or a number with a correct check digit standing alone.
            let labelled = firstMatch(#"(?i)\b(?:UPC|EAN|GTIN)(?:-?1[234])?\s*[:=]?\s*(\d[\d ]{6,16}\d)"#, text)
            let alone = firstMatch(#"^\s*(\d[\d ]{10,16}\d)\s*$"#, text)
            if let digits = (labelled ?? alone)?.filter(\.isNumber), [8, 12, 13, 14].contains(digits.count),
               labelled != nil || GTIN.isValid(digits) {
                fields.append(InventoryField(kind: .gtin, value: digits, provenance: .observed, box: line.box,
                                             verifiedChecksum: GTIN.isValid(digits)))
            }
            for name in manufacturers where firstMatch(#"(?<![A-Za-z])("# + NSRegularExpression.escapedPattern(for: name) + #")(?![A-Za-z])"#, text,
                                                       caseInsensitive: name.count > 3) != nil {
                fields.append(InventoryField(kind: .manufacturer, value: name, provenance: .observed, box: line.box))
                break
            }
            for pair in pairs(#"(?<![A-Za-z0-9.,:])(\d+(?:[.,]\d+)?(?:\s*[-–~]\s*\d+(?:[.,]\d+)?)?)\s*("# + units + #")(?![A-Za-z0-9:])"#, text) {
                fields.append(InventoryField(kind: .specification, value: pair.0, unit: pair.1, provenance: .observed, box: line.box))
            }
            if let rating = firstMatch(#"\b(IP\d{2})\b"#, text) {
                fields.append(InventoryField(kind: .specification, value: rating, provenance: .observed, box: line.box))
            }
        }
        fields += fromBarcodes(barcodes)
        return unique(fields)
    }

    static func fromBarcodes(_ barcodes: [DecodedBarcode]) -> [InventoryField] {
        var fields: [InventoryField] = []
        func add(_ kind: InventoryKind, _ value: String, _ code: DecodedBarcode, checksum: Bool? = nil) {
            fields.append(InventoryField(kind: kind, value: value, provenance: .barcode, box: code.box,
                                         verifiedChecksum: checksum))
        }
        for code in barcodes {
            switch code.content {
            case .gtin: add(.gtin, code.payload, code, checksum: code.validChecksum)
            case .gs1:
                let e = GS1.elements(code.payload)
                if let v = e["01"] { add(.gtin, v, code, checksum: GTIN.isValid(v)) }
                if let v = e["21"] { add(.serialNumber, v, code) }
                if let v = e["240"] { add(.partNumber, v, code) }
            case .text, .url, .wifi:
                // A code that spells out its meaning, e.g. "S/N: ABC123" or a bare MAC address.
                if code.content == .text {
                    let inner = parse(lines: [TextLine(text: code.payload, box: code.box)], barcodes: [])
                    fields += inner.map { var f = $0; f.provenance = .barcode; return f }
                }
            }
        }
        return fields
    }

    private static func clean(_ value: String, for kind: InventoryKind) -> String? {
        switch kind {
        case .serialNumber, .partNumber, .modelNumber:
            // The first token that looks like a code: letters or digits, with at least one digit.
            guard let token = firstMatch(#"^([A-Za-z0-9][A-Za-z0-9\-/._]{2,39})"#, value),
                  token.contains(where: \.isNumber) || kind == .modelNumber else { return nil }
            return token
        default:
            let trimmed = value.prefix(60).trimmingCharacters(in: .whitespaces)
            return trimmed.count >= 2 ? trimmed : nil
        }
    }

    static func normalizedMAC(_ value: String) -> String {
        let hex = value.uppercased().filter(\.isHexDigit)
        return stride(from: 0, to: hex.count, by: 2)
            .map { String(hex.dropFirst($0).prefix(2)) }.joined(separator: ":")
    }

    /// The same value from the same source only once.
    private static func unique(_ fields: [InventoryField]) -> [InventoryField] {
        var seen = Set<String>()
        return fields.filter { seen.insert("\($0.kind)|\($0.value.uppercased())|\($0.unit ?? "")|\($0.provenance)").inserted }
    }

    private static func allMatches(_ pattern: String, _ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: min(1, $0.numberOfRanges - 1)), in: text).map { String(text[$0]) }
        }
    }

    private static func pairs(_ pattern: String, _ text: String) -> [(String, String)] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            guard let a = Range($0.range(at: 1), in: text), let b = Range($0.range(at: 2), in: text) else { return nil }
            return (String(text[a]), String(text[b]))
        }
    }

    private static func firstMatch(_ pattern: String, _ text: String, caseInsensitive: Bool = false) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? .caseInsensitive : []),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: min(1, match.numberOfRanges - 1)), in: text) else { return nil }
        return String(text[range])
    }
}
