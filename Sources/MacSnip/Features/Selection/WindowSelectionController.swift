import AppKit

struct WindowSelection: Equatable, Sendable {
    let windowID: CGWindowID
    /// Quartz global frame.
    let frame: CGRect
}

@MainActor
protocol WindowSelecting: AnyObject {
    func selectWindow() async -> WindowSelection?
    func cancel()
}

@MainActor
final class WindowSelectionController: WindowSelecting, OverlayInteractionDelegate {
    private let geometry: DisplayGeometryServicing
    private let settings: () -> AppSettings
    private var session: OverlaySession?
    private var candidates: [WindowSelection] = []
    private var hovered: WindowSelection?
    private var continuation: CheckedContinuation<WindowSelection?, Never>?

    init(geometry: DisplayGeometryServicing, settings: @escaping () -> AppSettings) {
        self.geometry = geometry
        self.settings = settings
    }

    func selectWindow() async -> WindowSelection? {
        guard continuation == nil else { return nil }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<WindowSelection?, Never>) in
                continuation = c
                candidates = Self.visibleWindows()
                let s = settings()
                let session = OverlaySession(delegate: self, dimOpacity: s.overlayOpacity,
                                             borderColor: RegionSelectionController.color(hex: s.borderColorHex),
                                             cursor: .pointingHand)
                self.session = session
                session.show()
                updateHover(at: NSEvent.mouseLocation)
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    func cancel() { finish(nil) }

    private func finish(_ result: WindowSelection?) {
        session?.close()
        session = nil
        candidates = []
        hovered = nil
        let c = continuation
        continuation = nil
        c?.resume(returning: result)
    }

    /// On-screen, normal-level windows of other apps, front to back.
    nonisolated static func visibleWindows() -> [WindowSelection] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return info.compactMap { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowOwnerPID as String] as? Int32) != ownPID,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let id = w[kCGWindowNumber as String] as? UInt32,
                  let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  frame.width >= 40, frame.height >= 40
            else { return nil }
            return WindowSelection(windowID: id, frame: frame)
        }
    }

    private func updateHover(at appKitPoint: NSPoint) {
        let q = CoordinateConverter.appKitToQuartz(appKitPoint, primaryHeight: geometry.primaryHeight)
        hovered = candidates.first { $0.frame.contains(q) }
        let highlight = hovered.map { CoordinateConverter.quartzToAppKit($0.frame, primaryHeight: geometry.primaryHeight) }
        let label = hovered.map { "\(Int($0.frame.width)) × \(Int($0.frame.height))" }
        session?.update(highlight: highlight, label: label, anchor: appKitPoint)
    }

    // MARK: OverlayInteractionDelegate

    func overlayMouseDown(at global: NSPoint) { updateHover(at: global) }
    func overlayMouseDragged(to global: NSPoint) { updateHover(at: global) }
    func overlayMouseMoved(to global: NSPoint) { updateHover(at: global) }
    func overlayMouseUp(at global: NSPoint) {
        updateHover(at: global)
        if let hovered { finish(hovered) } else { NSSound.beep() }
    }
    func overlayCancelled() { finish(nil) }
}
