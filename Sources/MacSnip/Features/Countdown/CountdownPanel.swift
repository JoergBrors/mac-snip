import AppKit
import SwiftUI

@MainActor
final class CountdownModel: ObservableObject {
    @Published var remaining = 0
}

/// Empty parts of the countdown window move it.
final class WindowDragView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

private struct DragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragView { WindowDragView() }
    func updateNSView(_ nsView: WindowDragView, context: Context) {}
}

private struct CountdownBadge: View {
    @ObservedObject var model: CountdownModel
    var onCaptureNow: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text("\(model.remaining)")
                .font(.system(size: 56, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .accessibilityLabel(L10n.t("countdown.accessibility", model.remaining))
                .allowsHitTesting(false) // dragging the number moves the window
            HStack(spacing: 10) {
                Button(L10n.t("countdown.now"), action: onCaptureNow)
                    .buttonStyle(.borderedProminent)
                Button(L10n.t("countdown.cancel"), action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
            .fixedSize()
        }
        .padding(.horizontal, 28).padding(.vertical, 16)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(.regularMaterial)
                DragArea()
            }
        }
        .help(L10n.t("countdown.drag"))
    }
}

/// Small floating countdown. It is excluded from screen capture (`sharingType = .none`
/// and the ScreenCaptureKit content filter) and ordered out before the capture starts.
@MainActor
final class CountdownPanelController {
    private var panel: NSPanel?
    private let model = CountdownModel()
    private let onCaptureNow: () -> Void
    private let onCancel: () -> Void

    private static let originKey = "countdown.origin"
    private let defaults: UserDefaults?
    private var chosenOrigin: CGPoint?
    private var moveObserver: NSObjectProtocol?
    /// Capture area (AppKit coordinates) the window should leave free.
    var avoidedArea: CGRect?

    /// `defaults` keeps the position the user dragged the window to.
    init(defaults: UserDefaults? = nil, onCaptureNow: @escaping () -> Void = {}, onCancel: @escaping () -> Void) {
        self.defaults = defaults
        if let stored = defaults?.string(forKey: Self.originKey) { chosenOrigin = NSPointFromString(stored) }
        self.onCaptureNow = onCaptureNow
        self.onCancel = onCancel
    }

    func update(remaining: Int) {
        model.remaining = remaining
        if panel == nil { makePanel() }
    }

    func hide() {
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
        moveObserver = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func rememberPosition() {
        guard let origin = panel?.frame.origin else { return }
        chosenOrigin = origin
        defaults?.set(NSStringFromPoint(origin), forKey: Self.originKey)
    }

    private func makePanel() {
        let host = NSHostingView(rootView: CountdownBadge(model: model, onCaptureNow: onCaptureNow, onCancel: onCancel))
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: CGSize(width: max(size.width, 150), height: size.height)),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.hidesOnDeactivate = false // MacSnip is usually not the active app
        p.isReleasedWhenClosed = false
        p.sharingType = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.hidesOnDeactivate = false
        // The screen with keyboard focus comes first.
        let screens = ([NSScreen.main].compactMap { $0 } + NSScreen.screens).map(\.visibleFrame)
        p.setFrameOrigin(CountdownPlacement.origin(size: p.frame.size, screens: screens, avoiding: avoidedArea,
                                                   preferred: chosenOrigin))
        p.orderFrontRegardless()
        panel = p
        // Observed only after the initial placement: every later move is the user's.
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: p, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rememberPosition() }
        }
    }
}
