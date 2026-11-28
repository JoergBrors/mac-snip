import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// A display described in Quartz global coordinates (points, origin = top-left of the primary display,
/// y grows downward, secondary displays may have negative origins).
struct DisplayInfo: Equatable, Sendable, Identifiable {
    let id: UInt32
    let frame: CGRect
    let scale: CGFloat
}

/// Conversions between AppKit (bottom-left origin, y up), Quartz/CoreGraphics (top-left, y down)
/// and display-local ScreenCaptureKit coordinates.
enum CoordinateConverter {
    /// AppKit global rect -> Quartz global rect. `primaryHeight` is the height of the primary screen
    /// (the screen at AppKit origin (0,0)).
    static func appKitToQuartz(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func quartzToAppKit(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        appKitToQuartz(r, primaryHeight: primaryHeight) // the flip is its own inverse
    }

    static func appKitToQuartz(_ p: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: p.x, y: primaryHeight - p.y)
    }

    static func quartzToAppKit(_ p: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        appKitToQuartz(p, primaryHeight: primaryHeight)
    }

    /// Quartz global rect -> rect relative to the display's top-left corner (ScreenCaptureKit `sourceRect`).
    static func displayLocal(_ r: CGRect, in display: DisplayInfo) -> CGRect {
        r.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
    }

    /// Expands a rect outward so every edge lies on a whole device pixel of the given scale.
    static func pixelAligned(_ r: CGRect, scale: CGFloat) -> CGRect {
        guard scale > 0 else { return r }
        let minX = (r.minX * scale).rounded(.down) / scale
        let minY = (r.minY * scale).rounded(.down) / scale
        let maxX = (r.maxX * scale).rounded(.up) / scale
        let maxY = (r.maxY * scale).rounded(.up) / scale
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Display containing the point (Quartz coordinates), or the nearest display as fallback.
    static func display(containing p: CGPoint, in displays: [DisplayInfo]) -> DisplayInfo? {
        if let d = displays.first(where: { $0.frame.contains(p) }) { return d }
        return displays.min { distance(p, $0.frame) < distance(p, $1.frame) }
    }

    private static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// One display's contribution to a capture.
struct CaptureSegment: Equatable, Sendable {
    let display: DisplayInfo
    /// Pixel-aligned rect in Quartz global points.
    let globalRect: CGRect
    /// Display-local source rect in points (what ScreenCaptureKit receives).
    let sourceRect: CGRect
    let pixelWidth: Int
    let pixelHeight: Int
    /// Position in the output canvas, in output pixels, origin top-left.
    let destination: CGRect
}

/// Plan for capturing and compositing a selection that may span several displays.
///
/// Output scaling policy: the canvas uses the highest backing scale factor among the involved displays;
/// segments from lower-density displays are upscaled so no detail is lost on the sharper display.
struct CompositionPlan: Equatable, Sendable {
    let globalRect: CGRect
    let outputScale: CGFloat
    let canvasWidth: Int
    let canvasHeight: Int
    let segments: [CaptureSegment]
    var displayID: UInt32 { segments.first?.display.id ?? 0 }
}

enum CompositionPlanner {
    static let minimumSelectionSize: CGFloat = 1

    static func plan(selection: CGRect, displays: [DisplayInfo]) throws -> CompositionPlan {
        guard selection.origin.x.isFinite, selection.origin.y.isFinite,
              selection.width.isFinite, selection.height.isFinite,
              selection.width >= minimumSelectionSize, selection.height >= minimumSelectionSize
        else { throw CaptureError.invalidSelection }
        guard !displays.isEmpty else { throw CaptureError.displayUnavailable }

        struct Part { let display: DisplayInfo; let rect: CGRect }
        var parts: [Part] = []
        for d in displays {
            let inter = selection.intersection(d.frame)
            guard !inter.isNull, inter.width > 0, inter.height > 0 else { continue }
            let aligned = CoordinateConverter.pixelAligned(inter, scale: d.scale).intersection(d.frame)
            guard aligned.width > 0, aligned.height > 0 else { continue }
            parts.append(Part(display: d, rect: aligned))
        }
        guard !parts.isEmpty else { throw CaptureError.selectionOutsideDisplays }

        let outScale = parts.map(\.display.scale).max() ?? 1
        let union = parts.dropFirst().reduce(parts[0].rect) { $0.union($1.rect) }
        let canvasW = Int((union.width * outScale).rounded())
        let canvasH = Int((union.height * outScale).rounded())

        let segments = parts.map { part -> CaptureSegment in
            let local = CoordinateConverter.displayLocal(part.rect, in: part.display)
            let pw = max(Int((part.rect.width * part.display.scale).rounded()), 1)
            let ph = max(Int((part.rect.height * part.display.scale).rounded()), 1)
            // Round edges (not sizes) so neighbouring segments never leave 1px gaps.
            let x0 = ((part.rect.minX - union.minX) * outScale).rounded()
            let y0 = ((part.rect.minY - union.minY) * outScale).rounded()
            let x1 = ((part.rect.maxX - union.minX) * outScale).rounded()
            let y1 = ((part.rect.maxY - union.minY) * outScale).rounded()
            return CaptureSegment(
                display: part.display, globalRect: part.rect, sourceRect: local,
                pixelWidth: pw, pixelHeight: ph,
                destination: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        }
        return CompositionPlan(globalRect: union, outputScale: outScale,
                               canvasWidth: canvasW, canvasHeight: canvasH, segments: segments)
    }

    /// Validates a stored region against the current display configuration.
    static func validateLastRegion(_ record: LastCaptureRecord, displays: [DisplayInfo]) throws -> CGRect {
        let r = record.rect
        guard r.width >= minimumSelectionSize, r.height >= minimumSelectionSize else {
            throw CaptureError.lastCaptureInvalid
        }
        guard displays.contains(where: { $0.frame.intersects(r) }) else {
            throw CaptureError.lastCaptureInvalid
        }
        // The remembered display must still exist, otherwise the layout changed too much to trust the region.
        guard let d = displays.first(where: { $0.id == record.displayID }), d.frame.intersects(r) else {
            throw CaptureError.lastCaptureInvalid
        }
        return r
    }
}
