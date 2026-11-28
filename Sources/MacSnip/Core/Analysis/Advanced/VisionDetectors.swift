import CoreGraphics
import Foundation
import Vision

/// A recognized line of text with its position.
struct TextLine: Equatable, Sendable {
    var text: String
    var box: RelativeRect
}

/// Measurements with Apple's Vision framework (macOS 14+). A failing request yields no result.
enum VisionDetectors {
    static let minimumSceneConfidence = 0.3
    static let minimumObjectConfidence = 0.25

    static func scene(_ image: CGImage) -> [SceneLabel] {
        classify(image).filter { $0.confidence >= Float(minimumSceneConfidence) }.prefix(8)
            .map { SceneLabel(label: readable($0.identifier), confidence: rounded($0.confidence)) }
    }

    /// Prominent objects (found by saliency, then classified), animals, people and faces.
    static func objects(_ image: CGImage) -> [DetectedObject] {
        var result: [DetectedObject] = []
        let animals = VNRecognizeAnimalsRequest()
        perform(animals, image)
        for observation in animals.results ?? [] {
            guard let label = observation.labels.first else { continue }
            result.append(DetectedObject(kind: .animal, label: readable(label.identifier),
                                         box: RelativeRect(vision: observation.boundingBox),
                                         confidence: rounded(label.confidence)))
        }
        let people = VNDetectHumanRectanglesRequest()
        people.upperBodyOnly = false
        perform(people, image)
        result += (people.results ?? []).map {
            DetectedObject(kind: .person, label: "", box: RelativeRect(vision: $0.boundingBox),
                           confidence: rounded($0.confidence))
        }
        result += faces(image)
        let saliency = VNGenerateObjectnessBasedSaliencyImageRequest()
        perform(saliency, image)
        for region in (saliency.results?.first?.salientObjects ?? []).prefix(5) {
            let box = RelativeRect(vision: region.boundingBox)
            guard let crop = crop(image, box),
                  let best = classify(crop).first(where: { $0.confidence >= Float(minimumObjectConfidence) })
            else { continue }
            result.append(DetectedObject(kind: .object, label: readable(best.identifier), box: box,
                                         confidence: rounded(best.confidence)))
        }
        return result
    }

    /// Detects that there is a face and where; never whose it is.
    static func faces(_ image: CGImage) -> [DetectedObject] {
        let request = VNDetectFaceRectanglesRequest()
        perform(request, image)
        return (request.results ?? []).map {
            DetectedObject(kind: .face, label: "", box: RelativeRect(vision: $0.boundingBox),
                           confidence: rounded($0.confidence))
        }
    }

    static func textLines(_ image: CGImage) -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        perform(request, image)
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map {
                TextLine(text: $0.string, box: RelativeRect(vision: observation.boundingBox))
            }
        }
    }

    static func crop(_ image: CGImage, _ box: RelativeRect) -> CGImage? {
        let rect = CGRect(x: box.x * Double(image.width), y: box.y * Double(image.height),
                          width: box.width * Double(image.width), height: box.height * Double(image.height)).integral
        guard rect.width >= 16, rect.height >= 16, let shared = image.cropping(to: rect) else { return nil }
        return ownedCopy(shared)
    }

    /// A cropped CGImage shares the buffer of its source. For images decoded by ImageIO (PNG, TIFF), CoreImage
    /// then reads past the end of that buffer and the process crashes. Vision therefore only gets crops that were
    /// drawn into memory of their own.
    static func ownedCopy(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    private static func classify(_ image: CGImage) -> [VNClassificationObservation] {
        let request = VNClassifyImageRequest()
        perform(request, image)
        return (request.results ?? []).sorted { $0.confidence > $1.confidence }
    }

    private static func perform(_ request: VNRequest, _ image: CGImage) {
        try? VNImageRequestHandler(cgImage: image).perform([request])
    }

    private static func readable(_ identifier: String) -> String {
        identifier.replacingOccurrences(of: "_", with: " ")
    }

    private static func rounded(_ value: Float) -> Double { (Double(value) * 100).rounded() / 100 }
}
