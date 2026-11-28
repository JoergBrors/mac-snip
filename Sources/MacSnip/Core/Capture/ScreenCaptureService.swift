import CoreGraphics
import Foundation
import ScreenCaptureKit

protocol ScreenCapturing: Sendable {
    /// Captures the planned region (one `SCScreenshotManager` shot per display, then composed).
    func capture(plan: CompositionPlan, includeCursor: Bool) async throws -> CGImage
    func captureWindow(id: CGWindowID, includeCursor: Bool, includeShadow: Bool) async throws -> CGImage
}

/// ScreenCaptureKit implementation. MacSnip's own windows (overlay, countdown, preview) are always
/// excluded through the content filter, so they can never appear in a screenshot.
struct SCKCaptureService: ScreenCapturing {
    func capture(plan: CompositionPlan, includeCursor: Bool) async throws -> CGImage {
        let content = try await Self.shareableContent()
        let ownWindows = Self.ownWindows(in: content)
        var parts: [(CaptureSegment, CGImage)] = []
        for segment in plan.segments {
            try Task.checkCancellation()
            guard let display = content.displays.first(where: { $0.displayID == segment.display.id }) else {
                throw CaptureError.displayUnavailable
            }
            let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
            let config = SCStreamConfiguration()
            config.sourceRect = segment.sourceRect       // display-local points, top-left origin
            config.width = segment.pixelWidth            // native pixels: no resampling on the capture side
            config.height = segment.pixelHeight
            config.showsCursor = includeCursor
            config.captureResolution = .best
            config.scalesToFit = false
            do {
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                parts.append((segment, image))
            } catch {
                throw Self.map(error)
            }
        }
        return try ImageComposer.compose(parts: parts, plan: plan)
    }

    func captureWindow(id: CGWindowID, includeCursor: Bool, includeShadow: Bool) async throws -> CGImage {
        let content = try await Self.shareableContent()
        guard let window = content.windows.first(where: { $0.windowID == id }) else {
            throw CaptureError.windowUnavailable
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let info = SCShareableContent.info(for: filter)
        let scale = max(CGFloat(info.pointPixelScale), 1)
        let config = SCStreamConfiguration()
        config.width = max(Int((info.contentRect.width * scale).rounded()), 1)
        config.height = max(Int((info.contentRect.height * scale).rounded()), 1)
        config.showsCursor = includeCursor
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = !includeShadow
        do {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            throw Self.map(error)
        }
    }

    private static func shareableContent() async throws -> SCShareableContent {
        do {
            return try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw map(error)
        }
    }

    private static func ownWindows(in content: SCShareableContent) -> [SCWindow] {
        let pid = ProcessInfo.processInfo.processIdentifier
        return content.windows.filter { $0.owningApplication?.processID == pid }
    }

    static func map(_ error: Error) -> CaptureError {
        if error is CancellationError { return .captureFailed("cancelled") }
        if let known = error as? CaptureError { return known }
        let ns = error as NSError
        if ns.domain == SCStreamError.errorDomain {
            switch SCStreamError.Code(rawValue: ns.code) {
            case .userDeclined: return .permissionDenied
            case .noDisplayList, .noCaptureSource: return .displayUnavailable
            case .noWindowList: return .windowUnavailable
            case .attemptToStartStreamState, .failedApplicationConnectionInvalid: break
            default: break
            }
        }
        // Protected (DRM) content is returned blank/blocked by the system; surface other failures verbatim.
        return .captureFailed(ns.localizedDescription)
    }
}
