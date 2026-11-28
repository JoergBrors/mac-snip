import AppKit
import SwiftUI

enum ShareAction: Equatable {
    case share(ShareContent), copyDescription, copyText
}

/// The share button of preview and browser: a click shares the image only, the menu offers more.
struct ShareMenu: View {
    let textAvailable: Bool
    let perform: (ShareAction) -> Void

    var body: some View {
        Menu {
            ForEach(ShareContent.allCases, id: \.self) { content in
                Button(L10n.t(content.titleKey)) { perform(.share(content)) }
                    .disabled(content.needsAnalysis && !textAvailable)
            }
            Divider()
            Button(L10n.t("share.copyDescription")) { perform(.copyDescription) }.disabled(!textAvailable)
            Button(L10n.t("browser.copyText")) { perform(.copyText) }.disabled(!textAvailable)
            if !textAvailable { Text(L10n.t("share.analysisOff")) }
        } label: {
            Image(systemName: "square.and.arrow.up")
        } primaryAction: {
            perform(.share(.imageOnly))
        }
        .fixedSize()
        .help(L10n.t("preview.share"))
        .accessibilityLabel(L10n.t("preview.share"))
    }
}

@MainActor
final class ShareController {
    private let encoder: ImageEncoding
    private let clipboard: ClipboardServicing
    /// Returns the (possibly already running) analysis of an image.
    private let analyze: (ImageBox) async -> ImageAnalysis
    private var picker: NSSharingServicePicker?

    init(encoder: ImageEncoding, clipboard: ClipboardServicing,
         analyze: @escaping (ImageBox) async -> ImageAnalysis) {
        self.encoder = encoder
        self.clipboard = clipboard
        self.analyze = analyze
    }

    /// The items handed to the sharing service for the given content.
    func items(_ content: ShareContent, image: ImageBox, file: URL?, analysis: ImageAnalysis?,
               date: Date = Date()) async throws -> [Any] {
        func imageFile() throws -> URL { try file ?? ShareFiles.write(image.image, encoder: encoder, date: date) }
        guard content.needsAnalysis else { return [try imageFile()] }
        let a: ImageAnalysis
        if let analysis { a = analysis } else { a = await analyze(image) }
        switch content {
        case .imageOnly: return [try imageFile()]
        case .withDescription: return [try imageFile(), SharePackager.descriptionText(a)]
        case .withText:
            let text = SharePackager.recognizedText(a)
            return text.isEmpty ? [try imageFile()] : [try imageFile(), text]
        case .embeddedMetadata:
            let png = try SharePackager.pngWithMetadata(image.image, analysis: a)
            return [try ShareFiles.write(png, image: image.image, date: date)]
        case .package: return [try SharePackager.package(image.image, analysis: a, date: date)]
        }
    }

    func perform(_ action: ShareAction, image: ImageBox, file: URL?, analysis: ImageAnalysis? = nil,
                 date: Date = Date(), anchor: @escaping () -> NSView?) async {
        do {
            switch action {
            case .share(let content):
                let items = try await items(content, image: image, file: file, analysis: analysis, date: date)
                guard let view = anchor() else { return }
                NSApp.activate()
                let picker = NSSharingServicePicker(items: items)
                self.picker = picker
                picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
            case .copyDescription, .copyText:
                let a: ImageAnalysis
                if let analysis { a = analysis } else { a = await analyze(image) }
                let text = action == .copyText ? SharePackager.recognizedText(a) : SharePackager.descriptionText(a)
                guard !text.isEmpty else { return NSSound.beep() } // leave the clipboard as it is
                try clipboard.copyText(text)
            }
        } catch {
            LoggingService.shared.error("Sharing failed")
            NSSound.beep()
        }
    }
}
