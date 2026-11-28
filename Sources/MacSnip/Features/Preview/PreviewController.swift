import AppKit
import SwiftUI

@MainActor
final class PreviewActions {
    var copy: () -> Void = {}
    var open: () -> Void = {}
    var reveal: () -> Void = {}
    var share: (ShareAction) -> Void = { _ in }
    var saveAs: () -> Void = {}
    var dismiss: () -> Void = {}
    var hover: (Bool) -> Void = { _ in }
}

@MainActor
final class PreviewStatus: ObservableObject {
    @Published var working = false
}

private struct PreviewView: View {
    let image: NSImage
    let hasFile: Bool
    let actions: PreviewActions
    let textAvailable: Bool
    @ObservedObject var status: PreviewStatus
    /// File offered when the thumbnail is dragged into another app.
    let dragItem: () -> NSItemProvider

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: image)
                .resizable().scaledToFit()
                .frame(maxWidth: 260, maxHeight: 160)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(L10n.t("preview.thumbnail"))
                .onDrag(dragItem)
                .help(L10n.t("preview.drag"))
            HStack(spacing: 10) {
                icon("doc.on.doc", "preview.copy", actions.copy)
                icon("arrow.up.forward.app", "preview.open", actions.open)
                icon("folder", "preview.reveal", actions.reveal).disabled(!hasFile)
                ShareMenu(textAvailable: textAvailable, perform: actions.share)
                icon("square.and.arrow.down", "preview.saveAs", actions.saveAs)
                icon("xmark", "preview.dismiss", actions.dismiss)
            }
            if status.working {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(L10n.t("share.analyzing")).font(.caption)
                }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .onHover { actions.hover($0) }
    }

    private func icon(_ symbol: String, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .help(L10n.t(key))
            .accessibilityLabel(L10n.t(key))
    }
}

/// Floating thumbnail shown after a successful capture (bottom-right, auto-dismissing).
@MainActor
final class PreviewController {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var keepOpen = false
    private let encoder: ImageEncoding
    private let onCopyAgain: (CGImage) -> Void
    var sharing: ShareController?
    var textAvailable: () -> Bool = { false }
    /// A copy was written with "Save As…".
    var onSaved: (CGImage, URL) -> Void = { _, _ in }

    init(encoder: ImageEncoding, onCopyAgain: @escaping (CGImage) -> Void) {
        self.encoder = encoder
        self.onCopyAgain = onCopyAgain
    }

    func show(image: CGImage, fileURL: URL?, seconds: Double) {
        dismiss()
        keepOpen = false
        let ns = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))

        let actions = PreviewActions()
        actions.dismiss = { [weak self] in self?.dismiss() }
        actions.copy = { [weak self] in self?.onCopyAgain(image); self?.keepPreviewOpen() }
        actions.open = { [weak self] in
            self?.keepPreviewOpen()
            if let url = fileURL { NSWorkspace.shared.open(url) } else { self?.openTemporaryCopy(image) }
        }
        actions.reveal = { if let url = fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) } }
        let status = PreviewStatus()
        actions.share = { [weak self] action in self?.share(action, image: image, fileURL: fileURL, status: status) }
        // Stays open while the pointer is over it; the countdown restarts afterwards.
        actions.hover = { [weak self] inside in
            guard let self, !keepOpen else { return }
            if inside { cancelTimer() } else { startTimer(seconds) }
        }
        actions.saveAs = { [weak self] in self?.saveAs(image) }

        let encoder = self.encoder
        let box = ImageBox(image: image)
        let drag = { () -> NSItemProvider in
            let url = fileURL ?? (try? ShareFiles.write(box.image, encoder: encoder))
            return url.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        }
        let host = NSHostingView(rootView: PreviewView(image: ns, hasFile: fileURL != nil, actions: actions,
                                                       textAvailable: textAvailable(), status: status,
                                                       dragItem: drag))
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.hidesOnDeactivate = false // shown while the user works in another app
        p.isReleasedWhenClosed = false
        p.sharingType = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // On the display the user is working on, which is where the pointer ended the selection.
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - size.width - 20, y: f.minY + 20))
        }
        p.orderFrontRegardless()
        panel = p

        startTimer(seconds)
    }

    private func startTimer(_ seconds: Double) {
        cancelTimer()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    func dismiss() {
        cancelTimer()
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func cancelTimer() { dismissTask?.cancel(); dismissTask = nil }

    private func share(_ action: ShareAction, image: CGImage, fileURL: URL?, status: PreviewStatus) {
        keepPreviewOpen()
        guard let sharing, !status.working else { return }
        status.working = true
        resizePanel()
        Task { [weak self] in
            await sharing.perform(action, image: ImageBox(image: image), file: fileURL) { [weak self] in
                status.working = false
                return self?.panel?.contentView // nil once the preview was dismissed
            }
            status.working = false
            self?.resizePanel()
        }
    }

    /// The progress line changes the height of the panel.
    private func resizePanel() {
        Task { [weak self] in
            guard let panel = self?.panel, let view = panel.contentView else { return }
            panel.setContentSize(view.fittingSize)
        }
    }

    private func keepPreviewOpen() {
        keepOpen = true
        cancelTimer()
    }

    private func saveAs(_ image: CGImage) {
        keepPreviewOpen()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff]
        panel.nameFieldStringValue = "MacSnip.png"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let format: ImageFormat = switch url.pathExtension.lowercased() {
        case "jpg", "jpeg": .jpeg
        case "tif", "tiff": .tiff
        default: .png
        }
        let encoder = self.encoder
        let box = ImageBox(image: image)
        Task { [weak self] in
            let written = await Task.detached {
                guard let data = try? encoder.encode(box.image, format: format, jpegQuality: 0.9) else { return false }
                return (try? data.write(to: url)) != nil
            }.value
            if written { self?.onSaved(box.image, url) }
        }
    }

    /// Clipboard-only captures have no file: write a temporary PNG so "Open" works with the default viewer.
    private func openTemporaryCopy(_ image: CGImage) {
        if let url = try? ShareFiles.write(image, encoder: encoder) { NSWorkspace.shared.open(url) }
    }
}
