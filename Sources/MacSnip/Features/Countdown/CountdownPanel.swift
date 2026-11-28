import AppKit
import SwiftUI

@MainActor
final class CountdownModel: ObservableObject {
    @Published var remaining = 0
}

private struct CountdownBadge: View {
    @ObservedObject var model: CountdownModel
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text("\(model.remaining)")
                .font(.system(size: 56, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .accessibilityLabel(L10n.t("countdown.accessibility", model.remaining))
            Button(L10n.t("countdown.cancel"), action: onCancel)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 28).padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// Small floating countdown. It is excluded from screen capture (`sharingType = .none`
/// and the ScreenCaptureKit content filter) and ordered out before the capture starts.
@MainActor
final class CountdownPanelController {
    private var panel: NSPanel?
    private let model = CountdownModel()
    private let onCancel: () -> Void

    init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }

    func update(remaining: Int) {
        model.remaining = remaining
        if panel == nil { makePanel() }
    }

    func hide() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func makePanel() {
        let host = NSHostingView(rootView: CountdownBadge(model: model, onCancel: onCancel))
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
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.midX - p.frame.width / 2, y: f.maxY - p.frame.height - 24))
        }
        p.orderFrontRegardless()
        panel = p
    }
}
