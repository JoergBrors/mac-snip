import CoreGraphics
import Foundation
import Vision

/// What a decoded code contains.
enum BarcodeContent: String, Codable, Sendable {
    case gtin, url, wifi, gs1, text
}

struct DecodedBarcode: Codable, Equatable, Hashable, Sendable {
    /// E.g. "QR", "EAN13", "Code128".
    var symbology: String
    var payload: String
    var content: BarcodeContent
    /// True when a product number's check digit is correct.
    var validChecksum: Bool?
    var box: RelativeRect
    var confidence: Double?
}

/// Barcodes and QR codes with Vision (any orientation, macOS 14+).
enum BarcodeReader {
    static let maximumPayload = 2000

    static func read(_ image: CGImage) -> [DecodedBarcode] {
        let request = VNDetectBarcodesRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        var seen = Set<String>()
        return (request.results ?? []).compactMap { observation in
            guard let payload = observation.payloadStringValue, !payload.isEmpty else { return nil }
            let symbology = observation.symbology.rawValue.replacingOccurrences(of: "VNBarcodeSymbology", with: "")
            guard seen.insert(symbology + payload).inserted else { return nil }
            let classified = classify(String(payload.prefix(maximumPayload)), symbology: symbology)
            return DecodedBarcode(symbology: symbology, payload: String(payload.prefix(maximumPayload)),
                                  content: classified.content, validChecksum: classified.valid,
                                  box: RelativeRect(vision: observation.boundingBox),
                                  confidence: (Double(observation.confidence) * 100).rounded() / 100)
        }
    }

    static func classify(_ payload: String, symbology: String) -> (content: BarcodeContent, valid: Bool?) {
        let upper = symbology.uppercased()
        if upper.hasPrefix("EAN") || upper.hasPrefix("UPC") || upper.hasPrefix("ITF14") {
            if payload.allSatisfy(\.isNumber), [8, 12, 13, 14].contains(payload.count) {
                // UPC-E is a compressed form whose check digit refers to the expanded number.
                return (.gtin, upper.hasPrefix("UPCE") ? nil : GTIN.isValid(payload))
            }
        }
        let lower = payload.lowercased()
        if lower.hasPrefix("wifi:") { return (.wifi, nil) }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return (.url, nil) }
        if !GS1.elements(payload).isEmpty { return (.gs1, nil) }
        return (.text, nil)
    }
}

enum GTIN {
    /// Check digit of GTIN-8, -12 (UPC-A), -13 (EAN) and -14.
    static func isValid(_ value: String) -> Bool {
        let digits = value.compactMap(\.wholeNumberValue)
        guard digits.count == value.count, [8, 12, 13, 14].contains(digits.count), Set(digits) != [0] else { return false }
        let sum = digits.dropLast().reversed().enumerated()
            .reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        return (10 - sum % 10) % 10 == digits.last
    }
}

/// The GS1 application identifiers that matter for hardware: GTIN, batch, serial and part number.
enum GS1 {
    static func elements(_ payload: String) -> [String: String] {
        var result: [String: String] = [:]
        // Human readable form: (01)04012345678901(21)ABC123
        if payload.hasPrefix("(") {
            guard let regex = try? NSRegularExpression(pattern: #"\((\d{2,3})\)([^()]+)"#) else { return [:] }
            for match in regex.matches(in: payload, range: NSRange(payload.startIndex..., in: payload)) {
                if let a = Range(match.range(at: 1), in: payload), let v = Range(match.range(at: 2), in: payload) {
                    result[String(payload[a])] = String(payload[v])
                }
            }
        } else {
            // Raw element string with group separators: 01 + 14 digits, then 10/21/240 up to the separator.
            var rest = Substring(payload)
            for prefix in ["]d2", "]C1", "]Q3", "\u{1D}"] where rest.hasPrefix(prefix) { rest = rest.dropFirst(prefix.count) }
            guard rest.hasPrefix("01"), rest.count >= 16, rest.dropFirst(2).prefix(14).allSatisfy(\.isNumber),
                  GTIN.isValid(String(rest.dropFirst(2).prefix(14))) else { return [:] }
            result["01"] = String(rest.dropFirst(2).prefix(14))
            rest = rest.dropFirst(16)
            while !rest.isEmpty {
                if rest.first == "\u{1D}" { rest = rest.dropFirst(); continue }
                if rest.hasPrefix("17"), rest.count >= 8 { rest = rest.dropFirst(8); continue }
                guard let id = ["240", "10", "21"].first(where: { rest.hasPrefix($0) }) else { break }
                rest = rest.dropFirst(id.count)
                let value = rest.prefix { $0 != "\u{1D}" }
                result[id] = String(value)
                rest = rest.dropFirst(value.count)
            }
        }
        return result
    }
}
