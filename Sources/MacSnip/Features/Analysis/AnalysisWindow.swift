import AppKit
import SwiftUI

/// Result of an on-demand action: the analysis of a capture or clipboard image, or extracted text.
@MainActor
final class AnalysisModel: ObservableObject {
    enum Content: Equatable {
        case working
        case recognizing
        case analysis(ImageAnalysis)
        case text(String)
    }
    enum Translation: Equatable {
        case idle
        case working
        case done(String)
        case failed
    }
    @Published var content: Content = .working
    @Published private(set) var translation: Translation = .idle
    private let translator: any TextTranslating
    private var translationTask: Task<Void, Never>?

    init(translator: any TextTranslating = AppleIntelligenceTranslator()) { self.translator = translator }

    var targetLanguages: [String] { translator.targetLanguages }

    /// Translates only on request; the result is kept in memory for this window.
    @discardableResult
    func translate(into language: String) -> Task<Void, Never>? {
        guard case .text(let text) = content, !text.isEmpty else { return nil }
        resetTranslation()
        translation = .working
        let translator = self.translator
        translationTask = Task { [weak self] in
            let result: Translation
            do { result = .done(try await translator.translate(text, into: language)) } catch { result = .failed }
            if !Task.isCancelled { self?.translation = result }
        }
        return translationTask
    }

    func resetTranslation() {
        translationTask?.cancel()
        translationTask = nil
        translation = .idle
    }
    @Published var image: NSImage?
    /// Full-resolution image of the current result.
    private(set) var source: CGImage?
    /// Distinguishes results, so a slow earlier request cannot replace a newer one.
    private(set) var generation = 0

    func begin(_ image: CGImage, content initial: Content = .working) -> Int {
        generation += 1
        resetTranslation()
        self.image = NSImage(cgImage: image, size: .zero)
        source = image
        content = initial
        return generation
    }

    func finish(_ content: Content, generation: Int) {
        if generation == self.generation { self.content = content }
    }
}

/// A floating panel, so the result is visible while another application stays active.
@MainActor
enum AnalysisPanel {
    static func make(_ controller: NSViewController) -> NSPanel {
        let panel = NSPanel(contentViewController: controller)
        panel.styleMask = [.titled, .closable, .resizable, .nonactivatingPanel]
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.sharingType = .none // never part of a capture
        panel.setContentSize(NSSize(width: 520, height: 620))
        panel.center()
        return panel
    }
}

struct AnalysisView: View {
    @ObservedObject var model: AnalysisModel
    let copy: (String) -> Void
    var anonymize: (CGImage) -> Void = { _ in }
    @State private var showBoxes = true
    let share: (ShareAction, ImageAnalysis) -> Void
    var preferredLanguage: () -> String = { "" }
    var rememberLanguage: (String) -> Void = { _ in }
    @State private var chosenLanguage = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let image = model.image {
                    Image(nsImage: image).resizable().scaledToFit()
                        .overlay { if showBoxes, case .analysis(let a) = model.content { BoxOverlay(advanced: a.advanced) } }
                        .frame(maxWidth: .infinity, maxHeight: 240)
                        .accessibilityLabel(L10n.t("preview.thumbnail"))
                }
                switch model.content {
                case .working:
                    HStack { ProgressView().controlSize(.small); Text(L10n.t("share.analyzing")) }
                case .recognizing:
                    HStack { ProgressView().controlSize(.small); Text(L10n.t("analysis.recognizing")).font(.headline) }
                case .text(let text):
                    Text(L10n.t(text.isEmpty ? "analysis.noText" : "analysis.textCopied")).font(.headline)
                    if !text.isEmpty {
                        Text(text).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                        Button(L10n.t("browser.copyText")) { copy(text) }
                        Divider()
                        translationSection
                    }
                case .analysis(let a):
                    result(a)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 440, minHeight: 360)
    }

    @ViewBuilder private var translationSection: some View {
        let languages = model.targetLanguages
        if languages.isEmpty {
            Text(L10n.t("translate.unavailable")).font(.caption).foregroundStyle(.secondary)
        } else {
            let target = TranslationText.target(
                preferred: chosenLanguage.isEmpty ? preferredLanguage() : chosenLanguage,
                interface: L10n.t("translate.interfaceLanguage"), available: languages)
            HStack {
                Picker(L10n.t("translate.target"), selection: Binding(get: { target }, set: {
                    chosenLanguage = $0
                    rememberLanguage($0)
                    model.resetTranslation()
                })) {
                    ForEach(languages, id: \.self) { Text(Self.languageName($0)).tag($0) }
                }
                .frame(maxWidth: 280)
                Button(L10n.t("translate.action")) { model.translate(into: target) }
                    .disabled(model.translation == .working)
            }
            switch model.translation {
            case .idle:
                EmptyView()
            case .working:
                HStack { ProgressView().controlSize(.small); Text(L10n.t("translate.working")) }
            case .failed:
                Text(L10n.t("translate.failed")).foregroundStyle(.red)
            case .done(let translated):
                Text(L10n.t("translate.notice")).font(.caption).foregroundStyle(.secondary)
                Text(translated).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                Button(L10n.t("translate.copy")) { copy(translated) }
            }
        }
    }

    private static func languageName(_ code: String) -> String {
        Locale(identifier: L10n.t("translate.interfaceLanguage")).localizedString(forIdentifier: code) ?? code
    }

    /// The shown result in the form the export understands.
    private static func record(_ a: ImageAnalysis) -> ArchivedImage {
        ArchivedImage(id: UUID(), date: a.analyzedAt, source: .capture, mode: nil, width: 0, height: 0,
                      imageFile: "", thumbnailFile: "", byteSize: 0, contentHash: "", savedPath: nil, analysis: a)
    }

    @ViewBuilder private func result(_ a: ImageAnalysis) -> some View {
        HStack {
            Button(L10n.t("share.copyDescription")) { copy(SharePackager.descriptionText(a)) }
            Button(L10n.t("browser.copyText")) { copy(a.text) }.disabled(a.text.isEmpty)
            Spacer()
            ShareMenu(textAvailable: true) { share($0, a) }
        }
        Text(a.title).font(.title3.bold()).textSelection(.enabled)
        Text(a.summary).textSelection(.enabled)
        if let description = a.visualDescription, !description.isEmpty {
            Text(L10n.t("browser.imageDescription")).font(.headline)
            Text(description).textSelection(.enabled)
        }
        LabeledContent(L10n.t("browser.category")) { Text(L10n.t(a.category.titleKey)) }
        if !a.tags.isEmpty { LabeledContent(L10n.t("browser.tags")) { Text(a.tags.joined(separator: ", ")) } }
        if !a.facts.isEmpty {
            Text(L10n.t("browser.facts")).font(.headline)
            ForEach(a.facts, id: \.self) { fact in
                LabeledContent(fact.label) { Text(fact.value).textSelection(.enabled) }
            }
        }
        if !a.links.isEmpty {
            Text(L10n.t("browser.links")).font(.headline)
            ForEach(a.links, id: \.self) { Text($0).textSelection(.enabled) }
        }
        LabeledContent(L10n.t("browser.engine")) { Text(L10n.t(a.engine.titleKey)) }
        Divider()
        HStack {
            Toggle(L10n.t("advanced.showBoxes"), isOn: $showBoxes)
            Spacer()
            Button(L10n.t("export.action")) { InventoryExporter.run([Self.record(a)]) }
            Button(L10n.t("anonymize.action")) { if let image = model.source { anonymize(image) } }
        }
        AdvancedSections(advanced: a.advanced)
    }
}
