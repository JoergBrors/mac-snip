import CoreGraphics
import Foundation

/// Covers areas with opaque black. Unlike blurring, nothing of the original pixels remains in the result.
enum Redactor {
    /// Faces get a wider margin (hair, chin); text boxes a small one.
    static func padded(_ finding: SensitiveFinding, imageWidth: Int, imageHeight: Int) -> CGRect? {
        guard let box = finding.box else { return nil }
        let rect = CGRect(x: box.x * Double(imageWidth), y: box.y * Double(imageHeight),
                          width: box.width * Double(imageWidth), height: box.height * Double(imageHeight))
        // Text and codes: a margin of a fifth of the line thickness, whichever way the line runs.
        let thickness = min(rect.width, rect.height)
        let dx = finding.kind == .face ? rect.width * 0.2 : thickness * 0.2
        let dy = finding.kind == .face ? rect.height * 0.2 : thickness * 0.2
        return rect.insetBy(dx: -max(dx, 3), dy: -max(dy, 3))
            .intersection(CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight)).integral
    }

    static func redact(_ image: CGImage, findings: [SensitiveFinding]) throws -> CGImage {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw StorageError.encodingFailed }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.setShouldAntialias(false)
        for finding in findings {
            guard let rect = padded(finding, imageWidth: image.width, imageHeight: image.height), !rect.isNull
            else { continue }
            // The finding uses a top-left origin, the context a bottom-left one.
            context.fill(CGRect(x: rect.minX, y: CGFloat(image.height) - rect.maxY,
                                width: rect.width, height: rect.height))
        }
        guard let result = context.makeImage() else { throw StorageError.encodingFailed }
        return result
    }
}
