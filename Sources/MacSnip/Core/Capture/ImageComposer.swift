import CoreGraphics

enum ImageComposer {
    /// Draws every captured segment into one canvas following the plan's output scaling policy.
    /// A single segment that already matches the canvas is returned untouched (no extra copy).
    static func compose(parts: [(segment: CaptureSegment, image: CGImage)], plan: CompositionPlan) throws -> CGImage {
        if parts.count == 1, let only = parts.first,
           only.image.width == plan.canvasWidth, only.image.height == plan.canvasHeight {
            return only.image
        }
        guard let first = parts.first else { throw CaptureError.captureFailed("no image data") }
        let space = first.image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil, width: plan.canvasWidth, height: plan.canvasHeight, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { throw CaptureError.captureFailed("canvas allocation failed") }
        ctx.interpolationQuality = .high
        for (segment, image) in parts {
            // CGContext origin is bottom-left; the plan uses top-left.
            let d = segment.destination
            let flipped = CGRect(x: d.minX, y: CGFloat(plan.canvasHeight) - d.maxY, width: d.width, height: d.height)
            ctx.draw(image, in: flipped)
        }
        guard let out = ctx.makeImage() else { throw CaptureError.captureFailed("compose failed") }
        return out
    }
}
