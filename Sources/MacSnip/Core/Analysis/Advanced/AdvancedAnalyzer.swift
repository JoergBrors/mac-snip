import CoreGraphics
import Foundation

/// Runs the enabled features and keeps observations, metadata and assumptions apart.
struct AdvancedAnalyzer: Sendable {
    var interpreter: ImageInterpreting = ModelInterpreter()

    func analyze(_ image: ImageBox, features: Set<AnalysisFeature>, language: String) async -> AdvancedAnalysis? {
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
        return result
    }

    private static func measure(_ image: CGImage, features: Set<AnalysisFeature>)
        -> (analysis: AdvancedAnalysis, text: String) {
        var result = AdvancedAnalysis(features: AnalysisFeature.allCases.filter(features.contains))
        if features.contains(.scene) { result.scene = VisionDetectors.scene(image) }
        if features.contains(.objects) { result.objects = VisionDetectors.objects(image) }
        let needsText = features.contains(.privacy) || features.contains(.location) || features.contains(where: \.needsModel)
        let lines = needsText ? VisionDetectors.textLines(image) : []
        if features.contains(.privacy) { result.sensitive = sensitive(image, lines: lines) }
        return (result, lines.map(\.text).joined(separator: "\n"))
    }

    static func sensitive(_ image: CGImage, lines: [TextLine]) -> [SensitiveFinding] {
        VisionDetectors.faces(image).map { SensitiveFinding(kind: .face, masked: "", box: $0.box) }
            + SensitiveDetector.findings(in: lines)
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
