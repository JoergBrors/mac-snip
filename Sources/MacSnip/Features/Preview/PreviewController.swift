import AppKit
import SwiftUI

@MainActor
final class PreviewActions {
    var copy: () -> Void = {}
    var open: () -> Void = {}
    var reveal: () -> Void = {}
    var share: () -> Void = {}
    var saveAs: () -> Void = {}
    var dismiss: () -> Void = {}
}

private struct PreviewView: View {
    let image: NSImage
    let hasFile: Bool
    let actions: PreviewActions

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: image)
                .resizable().scaledToFit()
                .frame(maxWidth: 260, maxHeight: 160)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(L10n.t("preview.thumbnail"))
            HStack(spacing: 10) {
                icon("doc.on.doc", "preview.copy", actions.copy)
                icon("arrow.up.forward.app", "preview.open", actions.open)
                icon("folder", "preview.reveal", actions.reveal).disabled(!hasFile)
                icon("square.and.arrow.up", "preview.share", actions.share)
                icon("square.and.arrow.down", "preview.saveAs", actions.saveAs)
                icon("xmark", "preview.dismiss", actions.dismiss)
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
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
    private var currentImage: NSImage?
    private var currentFile: URL?
    private let encoder: ImageEncoding
    private let onCopyAgain: (CGImage) -> Void

    init(encoder: ImageEncoding, onCopyAgain: @escaping (CGImage) -> Void) {
        self.encoder = encoder
        self.onCopyAgain = onCopyAgain
    }

    func show(image: CGImage, fileURL: URL?, seconds: Double) {
        dismiss()
        let ns = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        currentImage = ns
        currentFile = fileURL

        let actions = PreviewActions()
        actions.dismiss = { [weak self] in self?.dismiss() }
        actions.copy = { [weak self] in self?.onCopyAgain(image); self?.cancelTimer() }
        actions.open = { [weak self] in
            self?.cancelTimer()
            if let url = fileURL { NSWorkspace.shared.open(url) } else { self?.openTemporaryCopy(image) }
        }
        actions.reveal = { if let url = fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) } }
        actions.share = { [weak self] in self?.share(ns) }
        actions.saveAs = { [weak self] in self?.saveAs(image) }

        let host = NSHostingView(rootView: PreviewView(image: ns, hasFile: fileURL != nil, actions: actions))
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.isReleasedWhenClosed = false
        p.sharingType = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - size.width - 20, y: f.minY + 20))
        }
        p.orderFrontRegardless()
        panel = p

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
        currentImage = nil
    }

    private func cancelTimer() { dismissTask?.cancel(); dismissTask = nil }

    private func share(_ image: NSImage) {
        cancelTimer()
        guard let view = panel?.contentView else { return }
        NSSharingServicePicker(items: [image]).show(relativeTo: .zero, of: view, preferredEdge: .minY)
    }

    private func saveAs(_ image: CGImage) {
        cancelTimer()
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
        Task.detached {
            if let data = try? encoder.encode(image, format: format, jpegQuality: 0.9) { try? data.write(to: url) }
        }
    }

    /// Clipboard-only captures have no file: write a temporary PNG so "Open" works with the default viewer.
    private func openTemporaryCopy(_ image: CGImage) {
        let encoder = self.encoder
        Task.detached {
            guard let data = try? encoder.encode(image, format: .png, jpegQuality: 1) else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("MacSnip-\(UUID().uuidString).png")
            if (try? data.write(to: url)) != nil { await MainActor.run { _ = NSWorkspace.shared.open(url) } }
        }
    }
}
