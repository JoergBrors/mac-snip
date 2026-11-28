import AppKit
import QuartzCore

enum CaptureFrameGeometry {
    static let lineWidth: CGFloat = 3

    /// Centre line of the frame (AppKit global coordinates): just outside the capture area, but pushed
    /// inward where that would leave the desktop, so full-screen captures show a frame too.
    static func frameRect(around rect: CGRect, screens: [CGRect]) -> CGRect {
        let outer = rect.insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
        guard let first = screens.first else { return outer }
        let desktop = screens.dropFirst().reduce(first) { $0.union($1) }
        return outer.intersection(desktop.insetBy(dx: lineWidth / 2, dy: lineWidth / 2))
    }
}

/// Glowing, click-through frame marking the area of a pending delayed capture. Its windows belong to MacSnip
/// (excluded by the capture filter) and are closed before the capture starts.
@MainActor
final class CaptureFrameController {
    private var windows: [NSWindow] = []

    /// `rect` is in AppKit global coordinates.
    func show(around rect: CGRect, color: NSColor) {
        hide()
        let screens = NSScreen.screens
        let frame = CaptureFrameGeometry.frameRect(around: rect, screens: screens.map(\.frame))
        guard !frame.isNull else { return }
        let glowReach: CGFloat = 24
        for screen in screens where screen.frame.intersects(frame.insetBy(dx: -glowReach, dy: -glowReach)) {
            let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .screenSaver
            window.ignoresMouseEvents = true // menus and tooltips below stay fully usable
            window.isReleasedWhenClosed = false
            window.sharingType = .none
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.wantsLayer = true
            let local = frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
            view.layer?.addSublayer(Self.glowLayer(local, color: color, scale: screen.backingScaleFactor))
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    func hide() {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
    }

    private static func glowLayer(_ rect: CGRect, color: NSColor, scale: CGFloat) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.contentsScale = scale
        layer.path = CGPath(rect: rect, transform: nil)
        layer.fillColor = nil
        layer.strokeColor = color.cgColor
        layer.lineWidth = CaptureFrameGeometry.lineWidth
        layer.shadowColor = color.cgColor
        layer.shadowOffset = .zero
        layer.shadowRadius = 10
        layer.shadowOpacity = 1
        // The shadow follows the stroke only, so it glows on both sides without tinting the area.
        layer.shadowPath = layer.path?.copy(strokingWithWidth: CaptureFrameGeometry.lineWidth * 2,
                                            lineCap: .butt, lineJoin: .miter, miterLimit: 10)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let pulse = CABasicAnimation(keyPath: "shadowOpacity")
            pulse.fromValue = 1
            pulse.toValue = 0.25
            pulse.duration = 0.7
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            layer.add(pulse, forKey: "pulse")
        }
        return layer
    }
}
