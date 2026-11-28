import CoreGraphics
import Foundation
import Vision

/// Finds the quarter turn that makes the text in a picture upright, and maps positions back.
enum Orientation {
    /// Another rotation must read clearly better than the picture as it is.
    static let requiredAdvantage = 1.25
    static let probeEdge = 1600

    /// Clockwise quarter turns (0...3) that give the most readable text; 0 when there is no clear winner.
    static func detect(_ image: CGImage) -> Int {
        let probe = ImageLibrary.scaled(image, maximumEdge: probeEdge)
        let scores = (0..<4).map { turns in rotated(probe, turns: turns).map(score) ?? 0 }
        return choose(scores)
    }

    static func choose(_ scores: [Double]) -> Int {
        guard scores.count == 4, let best = scores.indices.max(by: { scores[$0] < scores[$1] }),
              best != 0, scores[best] > scores[0] * requiredAdvantage, scores[best] > 1 else { return 0 }
        return best
    }

    /// Confidence-weighted number of letters and digits in lines that run from left to right.
    private static func score(_ image: CGImage) -> Double {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).reduce(0) { total, line in
            guard let candidate = line.topCandidates(1).first, candidate.confidence >= 0.3 else { return total }
            let dx = Double(line.topRight.x - line.topLeft.x) * Double(image.width)
            let dy = Double(line.topRight.y - line.topLeft.y) * Double(image.height)
            guard dx > 0, abs(dy) < dx else { return total } // sideways or upside down
            return total + Double(candidate.confidence)
                * Double(candidate.string.filter { $0.isLetter || $0.isNumber }.count)
        }
    }

    /// A copy with its own memory, turned clockwise by `turns` quarters.
    static func rotated(_ image: CGImage, turns: Int) -> CGImage? {
        let turns = ((turns % 4) + 4) % 4
        if turns == 0 { return image }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let size = turns % 2 == 0 ? CGSize(width: w, height: h) : CGSize(width: h, height: w)
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: -CGFloat(turns) * .pi / 2) // negative = clockwise in a bottom-left system
        context.draw(image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        return context.makeImage()
    }
}

extension RelativeRect {
    /// Converts a position found in a picture rotated clockwise by `turns` back to the original picture.
    func unrotated(turns: Int) -> RelativeRect {
        switch ((turns % 4) + 4) % 4 {
        case 1: RelativeRect(x: y, y: 1 - x - width, width: height, height: width)
        case 2: RelativeRect(x: 1 - x - width, y: 1 - y - height, width: width, height: height)
        case 3: RelativeRect(x: 1 - y - height, y: x, width: height, height: width)
        default: self
        }
    }
}
