import AppKit

@MainActor
protocol RegionSelecting: AnyObject {
    /// Returns the selection in Quartz global coordinates, or nil when cancelled.
    func selectRegion() async -> CGRect?
    func cancel()
}

@MainActor
final class RegionSelectionController: RegionSelecting, OverlayInteractionDelegate {
    static let minimumSize: CGFloat = 3

    private let geometry: DisplayGeometryServicing
    private let settings: () -> AppSettings
    private var session: OverlaySession?
    private var start: NSPoint?
    private var continuation: CheckedContinuation<CGRect?, Never>?

    init(geometry: DisplayGeometryServicing, settings: @escaping () -> AppSettings) {
        self.geometry = geometry
        self.settings = settings
    }

    func selectRegion() async -> CGRect? {
        guard continuation == nil else { return nil }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<CGRect?, Never>) in
                continuation = c
                let s = settings()
                let session = OverlaySession(delegate: self, dimOpacity: s.overlayOpacity,
                                             borderColor: Self.color(hex: s.borderColorHex))
                self.session = session
                session.show()
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    func cancel() { finish(nil) }

    private func finish(_ rect: CGRect?) {
        session?.close()
        session = nil
        start = nil
        let c = continuation
        continuation = nil
        c?.resume(returning: rect)
    }

    // MARK: OverlayInteractionDelegate

    func overlayMouseDown(at p: NSPoint) {
        start = p
        session?.update(highlight: nil, label: nil, anchor: nil)
    }

    func overlayMouseDragged(to p: NSPoint) {
        guard let start else { return }
        let rect = Self.rect(from: start, to: p)
        session?.update(highlight: rect, label: sizeLabel(for: rect, at: p), anchor: p)
    }

    func overlayMouseUp(at p: NSPoint) {
        guard let start else { return }
        let rect = Self.rect(from: start, to: p)
        guard rect.width >= Self.minimumSize, rect.height >= Self.minimumSize else {
            // Empty/too small selection: reject and let the user try again.
            self.start = nil
            session?.update(highlight: nil, label: nil, anchor: nil)
            NSSound.beep()
            return
        }
        finish(CoordinateConverter.appKitToQuartz(rect, primaryHeight: geometry.primaryHeight))
    }

    func overlayMouseMoved(to p: NSPoint) {}
    func overlayCancelled() { finish(nil) }

    // MARK: Helpers

    static func rect(from a: NSPoint, to b: NSPoint) -> NSRect {
        NSRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    private func sizeLabel(for rect: NSRect, at p: NSPoint) -> String {
        let scale = NSScreen.screens.first { $0.frame.contains(p) }?.backingScaleFactor ?? 1
        return "\(Int((rect.width * scale).rounded())) × \(Int((rect.height * scale).rounded()))"
    }

    static func color(hex: String) -> NSColor {
        guard let c = RGBHex.parse(hex) else { return .systemBlue }
        return NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
    }
}
