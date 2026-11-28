import CoreGraphics
import Foundation

/// Runs the enabled features and keeps observations, metadata and assumptions apart.
struct AdvancedAnalyzer: Sendable {
    var interpreter: ImageInterpreting = ModelInterpreter()

    /// `image` is already upright; `rotation` is the clockwise quarter turn that was applied, so that all
    /// positions can be reported relative to the original picture.
    func analyze(_ image: ImageBox, features: Set<AnalysisFeature>, language: String,
                 rotation: Int = 0) async -> AdvancedAnalysis? {
        guard !features.isEmpty else { return nil }
        let measured = await Task.detached(priority: .utility) { Self.measure(image.image, features: features) }.value
        var result = measured.analysis
        if features.contains(.metadata) { result.fileMetadata = image.metadata }
        let needsModel = features.filter(\.needsModel)
        if !needsModel.isEmpty {
            let request = InterpretationRequest(features: needsModel, language: language, recognizedText: measured.text)
            if let interpretation = await interpreter.interpret(image, request: request) {
                result.interpretation = interpretation.isEmpty ? nil : interpretation
            } else {
                result.unavailable = AnalysisFeature.allCases.filter(needsModel.contains)
            }
        }
        if features.contains(.location) {
            result.locations = Self.locations(metadata: image.metadata, text: measured.text,
                                              interpretation: result.interpretation)
        }
        if features.contains(.orientation) { result.textRotation = rotation }
        return Self.restore(result, rotation: rotation)
    }

    static func restore(_ analysis: AdvancedAnalysis, rotation: Int) -> AdvancedAnalysis {
        guard rotation != 0 else { return analysis }
        var a = analysis
        a.objects = a.objects.map { var v = $0; v.box = v.box.unrotated(turns: rotation); return v }
        a.sensitive = a.sensitive.map { var v = $0; v.box = v.box?.unrotated(turns: rotation); return v }
        a.barcodes = a.barcodes?.map { var v = $0; v.box = v.box.unrotated(turns: rotation); return v }
        a.inventory = a.inventory?.map { var v = $0; v.box = v.box?.unrotated(turns: rotation); return v }
        return a
    }

    private static func measure(_ image: CGImage, features: Set<AnalysisFeature>)
        -> (analysis: AdvancedAnalysis, text: String) {
        var result = AdvancedAnalysis(features: AnalysisFeature.allCases.filter(features.contains))
        if features.contains(.scene) { result.scene = VisionDetectors.scene(image) }
        if features.contains(.objects) { result.objects = VisionDetectors.objects(image) }
        let needsText = features.contains(.privacy) || features.contains(.location) || features.contains(.inventory)
            || features.contains(where: \.needsModel)
        let lines = needsText ? VisionDetectors.textLines(image) : []
        let needsCodes = features.contains(.barcodes) || features.contains(.privacy)
        let codes = needsCodes ? BarcodeReader.read(image) : []
        if features.contains(.barcodes) { result.barcodes = codes }
        let hardware = HardwareParser.parse(lines: lines, barcodes: features.contains(.barcodes) ? codes : [])
        if features.contains(.inventory) { result.inventory = hardware }
        if features.contains(.privacy) {
            result.sensitive = sensitive(image, lines: lines, barcodes: codes)
        }
        return (result, lines.map(\.text).joined(separator: "\n"))
    }

    /// Faces, sensitive text, device identifiers and codes. Every code except a plain product number counts,
    /// because it may encode a serial number or a password.
    static func sensitive(_ image: CGImage, lines: [TextLine], barcodes: [DecodedBarcode]) -> [SensitiveFinding] {
        var findings = VisionDetectors.faces(image).map { SensitiveFinding(kind: .face, masked: "", box: $0.box) }
        findings += SensitiveDetector.findings(in: lines)
        findings += HardwareParser.parse(lines: lines, barcodes: []).compactMap { field in
            let kind: SensitiveKind? = switch field.kind {
            case .serialNumber: .serialNumber
            case .macAddress: .macAddress
            case .imei: .imei
            default: nil
            }
            return kind.map { SensitiveFinding(kind: $0, masked: SensitiveDetector.mask(field.value), box: field.box) }
        }
        findings += barcodes.filter { $0.content != .gtin }.map {
            SensitiveFinding(kind: .code, masked: $0.symbology, box: $0.box)
        }
        return findings
    }

    /// Everything to cover in an anonymized copy: searched in the picture as it is and, if needed, upright.
    static func sensitiveForRedaction(_ image: CGImage) -> [SensitiveFinding] {
        var findings: [SensitiveFinding] = []
        for turns in Set([0, Orientation.detect(image)]) {
            guard let view = Orientation.rotated(image, turns: turns) else { continue }
            findings += sensitive(view, lines: VisionDetectors.textLines(view), barcodes: BarcodeReader.read(view))
                .map { var f = $0; f.box = f.box?.unrotated(turns: turns); return f }
        }
        return findings
    }

    /// Every hint keeps its source. Coordinates are shown as they are; looking them up would need the network.
    static func locations(metadata: FileMetadata?, text: String, interpretation: Interpretation?) -> [LocationHint] {
        var hints: [LocationHint] = []
        if let gps = metadata?.gps {
            hints.append(LocationHint(
                place: String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), gps.latitude, gps.longitude),
                basis: "GPS", provenance: .metadata))
        }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.address.rawValue) {
            for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).prefix(5) {
                if let range = Range(match.range, in: text) {
                    // The address is in the picture; that the picture was taken there does not follow.
                    hints.append(LocationHint(place: String(text[range]).replacingOccurrences(of: "\n", with: ", "),
                                              basis: "text", provenance: .observed))
                }
            }
        }
        hints += (interpretation?.locations ?? []).map {
            LocationHint(place: $0.name, basis: $0.reason, provenance: .assumption)
        }
        return hints
    }
}
