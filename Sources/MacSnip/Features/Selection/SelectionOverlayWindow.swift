import AppKit

@MainActor
protocol OverlayInteractionDelegate: AnyObject {
    func overlayMouseDown(at global: NSPoint)
    func overlayMouseDragged(to global: NSPoint)
    func overlayMouseUp(at global: NSPoint)
    func overlayMouseMoved(to global: NSPoint)
    func overlayCancelled()
}

/// Full-screen, borderless, transparent window (one per display) that dims the screen and shows the selection.
final class SelectionOverlayWindow: NSWindow {
    let overlayView: SelectionOverlayView

    init(screen: NSScreen, delegate: OverlayInteractionDelegate) {
        overlayView = SelectionOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
        overlayView.screenFrame = screen.frame
        overlayView.interaction = delegate
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        contentView = overlayView
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        sharingType = .none // hint only; the guarantee is the ScreenCaptureKit exclusion filter + closing first
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class SelectionOverlayView: NSView {
    weak var interaction: OverlayInteractionDelegate?
    var screenFrame: NSRect = .zero
    var dimOpacity: CGFloat = 0.35 { didSet { needsDisplay = true } }
    var borderColor: NSColor = .systemBlue { didSet { needsDisplay = true } }
    /// Highlighted rectangle in global AppKit coordinates.
    var highlight: NSRect? { didSet { needsDisplay = true } }
    var label: String? { didSet { needsDisplay = true } }
    /// Global point that decides on which screen the size label is drawn.
    var labelAnchor: NSPoint? { didSet { needsDisplay = true } }
    var cursor: NSCursor = .crosshair

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isOpaque: Bool { false }

    override func resetCursorRects() { addCursorRect(bounds, cursor: cursor) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    private func global(_ event: NSEvent) -> NSPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    }

    override func mouseDown(with event: NSEvent) { interaction?.overlayMouseDown(at: global(event)) }
    override func mouseDragged(with event: NSEvent) { interaction?.overlayMouseDragged(to: global(event)) }
    override func mouseUp(with event: NSEvent) { interaction?.overlayMouseUp(at: global(event)) }
    override func mouseMoved(with event: NSEvent) {
        cursor.set()
        interaction?.overlayMouseMoved(to: global(event))
    }
    override func mouseEntered(with event: NSEvent) {
        window?.makeKey() // so Escape reaches the overlay under the pointer
        cursor.set()
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { interaction?.overlayCancelled() } else { super.keyDown(with: event) }
    }
    override func cancelOperation(_ sender: Any?) { interaction?.overlayCancelled() }

    override func draw(_ dirtyRect: NSRect) {
        // Dim everything...
        NSColor.black.withAlphaComponent(dimOpacity).setFill()
        bounds.fill(using: .copy)

        guard let global = highlight else { return }
        let hole = global.intersection(screenFrame)
        guard !hole.isNull, hole.width > 0, hole.height > 0 else { return }
        let local = hole.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)

        // ...except the selection. Alpha is kept barely above zero: fully transparent pixels
        // would let mouse events fall through to the windows below.
        NSColor.black.withAlphaComponent(0.01).setFill()
        local.fill(using: .copy)

        borderColor.setStroke()
        let path = NSBezierPath(rect: local.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        path.stroke()

        if let label, let anchor = labelAnchor, screenFrame.contains(anchor) {
            drawLabel(label, near: local)
        }
    }

    private func drawLabel(_ text: String, near rect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        let pad: CGFloat = 6
        var box = NSRect(x: rect.maxX - size.width - pad * 2, y: rect.minY - size.height - pad * 2 - 6,
                         width: size.width + pad * 2, height: size.height + pad)
        if box.minY < 4 { box.origin.y = rect.minY + 6 } // no room below: draw inside
        box.origin.x = min(max(box.origin.x, 4), bounds.width - box.width - 4)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
        str.draw(at: NSPoint(x: box.minX + pad, y: box.minY + pad / 2))
    }
}

/// Owns the overlay windows for all connected displays.
@MainActor
final class OverlaySession {
    private(set) var windows: [SelectionOverlayWindow] = []
    private var screenObserver: NSObjectProtocol?
    private weak var delegate: OverlayInteractionDelegate?

    init(delegate: OverlayInteractionDelegate, dimOpacity: Double, borderColor: NSColor, cursor: NSCursor = .crosshair) {
        self.delegate = delegate
        for screen in NSScreen.screens {
            let w = SelectionOverlayWindow(screen: screen, delegate: delegate)
            w.overlayView.dimOpacity = dimOpacity
            w.overlayView.borderColor = borderColor
            w.overlayView.cursor = cursor
            windows.append(w)
        }
        // A changing display layout invalidates the overlays: cancel the selection.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.delegate?.overlayCancelled() }
        }
    }

    func show() {
        NSApp.activate()
        for w in windows { w.orderFrontRegardless() }
        let mouse = NSEvent.mouseLocation
        (windows.first { $0.frame.contains(mouse) } ?? windows.first)?.makeKey()
        windows.forEach { $0.invalidateCursorRects(for: $0.overlayView) }
        NSCursor.crosshair.set()
    }

    func update(highlight: NSRect?, label: String?, anchor: NSPoint?) {
        for w in windows {
            w.overlayView.highlight = highlight
            w.overlayView.label = label
            w.overlayView.labelAnchor = anchor
        }
    }

    func close() {
        if let o = screenObserver { NotificationCenter.default.removeObserver(o); screenObserver = nil }
        for w in windows {
            w.overlayView.interaction = nil
            w.orderOut(nil)
            w.close()
        }
        windows.removeAll()
        NSCursor.arrow.set()
    }
}
