import SwiftUI

/// Browses the image library: filters and search, thumbnails, and the structured metadata of the selection.
struct LibraryBrowserView: View {
    @ObservedObject var model: LibraryBrowserModel
    @ObservedObject var settings: SettingsModel
    @State private var confirmClear = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            if !settings.settings.libraryEnabled {
                HStack {
                    Image(systemName: "pause.circle")
                    Text(L10n.t("browser.disabled"))
                    Spacer()
                    Button(L10n.t("browser.enable")) { settings.settings.libraryEnabled = true }
                }
                .padding(10).background(.yellow.opacity(0.15))
            }
            HSplitView {
                grid.frame(minWidth: 380)
                detail.frame(minWidth: 320, idealWidth: 400)
            }
            Divider()
            HStack {
                Text(L10n.t("settings.library.usage", model.items.count,
                            ByteCountFormatter.string(fromByteCount: model.usedBytes, countStyle: .file)))
                if let message = model.message { Text(message).foregroundStyle(.secondary) }
                Spacer()
                Button(L10n.t("export.action")) { InventoryExporter.run(model.filtered) }
                    .disabled(model.filtered.isEmpty)
                Button(L10n.t("settings.history.clear"), role: .destructive) { confirmClear = true }
                    .disabled(model.items.isEmpty)
            }
            .font(.callout).padding(8)
        }
        .frame(minWidth: 760, minHeight: 440)
        .task { await model.reload() }
        .task(id: model.searchRequests) {
            guard model.searchRequests > 0 else { return }
            try? await Task.sleep(for: .milliseconds(150)) // the window may just have opened
            searchFocused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: ImageLibrary.didChange).receive(on: RunLoop.main)) { _ in
            Task { await model.reload() }
        }
        .confirmationDialog(L10n.t("browser.clearConfirm"), isPresented: $confirmClear) {
            Button(L10n.t("settings.history.clear"), role: .destructive) { model.clear() }
        }
    }

    private var toolbar: some View {
        HStack {
            TextField(L10n.t("browser.search"), text: $model.query).textFieldStyle(.roundedBorder)
                .focused($searchFocused)
            Picker(L10n.t("browser.source"), selection: $model.source) {
                Text(L10n.t("browser.all")).tag(ImageSource?.none)
                ForEach(ImageSource.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag(ImageSource?.some($0)) }
            }.fixedSize()
            Picker(L10n.t("browser.category"), selection: $model.category) {
                Text(L10n.t("browser.all")).tag(ContentCategory?.none)
                ForEach(ContentCategory.allCases, id: \.self) {
                    Text(L10n.t($0.titleKey)).tag(ContentCategory?.some($0))
                }
            }.fixedSize()
            Picker(L10n.t("browser.trait"), selection: $model.trait) {
                Text(L10n.t("browser.all")).tag(AnalysisTrait?.none)
                ForEach(AnalysisTrait.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag(AnalysisTrait?.some($0)) }
            }.fixedSize()
        }
        .padding(10)
    }

    @ViewBuilder private var grid: some View {
        if model.filtered.isEmpty {
            Text(L10n.t(model.items.isEmpty ? "browser.empty" : "browser.noMatch"))
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                    ForEach(model.filtered) { cell($0) }
                }
                .padding(12)
            }
        }
    }

    private func cell(_ item: ArchivedImage) -> some View {
        Button { model.selection = item.id } label: {
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if let image = model.thumbnails[item.id] { Image(nsImage: image).resizable().scaledToFit() }
                    else { Image(systemName: "photo") }
                }
                .frame(maxWidth: .infinity).frame(height: 110)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                Text(title(item)).lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: item.source == .clipboard ? "doc.on.clipboard" : "scissors")
                    Text(item.date.formatted(date: .abbreviated, time: .shortened))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(6)
            .background(model.selection == item.id ? Color.accentColor.opacity(0.2) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title(item)), \(item.date.formatted())")
    }

    private func title(_ item: ArchivedImage) -> String {
        if let t = item.analysis?.title, !t.isEmpty { return t }
        return L10n.t(item.source.titleKey)
    }

    @ViewBuilder private var detail: some View {
        if let item = model.selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let preview = model.preview {
                        Image(nsImage: preview).resizable().scaledToFit().frame(maxHeight: 260)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel(L10n.t("preview.thumbnail"))
                    }
                    HStack {
                        action("doc.on.doc", "preview.copy") { model.copyImage(item) }
                        action("arrow.up.forward.app", "preview.open") { model.open(item) }
                        action("folder", "preview.reveal") { model.reveal(item) }
                        action("square.and.arrow.down", "preview.saveAs") { model.export(item) }
                        ShareMenu(textAvailable: item.analysis != nil || settings.settings.analyzeContent) {
                            model.share(item, action: $0)
                        }
                        .disabled(model.busy.contains(item.id))
                        action("sparkles", "browser.reanalyze") { model.reanalyze(item) }
                            .disabled(model.busy.contains(item.id))
                        if model.busy.contains(item.id) { ProgressView().controlSize(.small) }
                        Spacer()
                        action("eye.slash", "anonymize.action") { model.anonymize(item) }
                        action("trash", "settings.history.remove") { model.remove(item) }
                    }
                    metadata(item)
                }
                .padding(14)
            }
        } else {
            Text(L10n.t("browser.select")).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func metadata(_ item: ArchivedImage) -> some View {
        if let a = item.analysis {
            Text(a.title).font(.title3.bold()).textSelection(.enabled)
            Text(a.summary).textSelection(.enabled)
            if let description = a.visualDescription, !description.isEmpty {
                section("browser.imageDescription") { Text(description).textSelection(.enabled) }
            }
            row("browser.category", L10n.t(a.category.titleKey))
            if !a.tags.isEmpty { row("browser.tags", a.tags.joined(separator: ", ")) }
            if !a.facts.isEmpty {
                section("browser.facts") { ForEach(a.facts, id: \.self) { fact in
                    LabeledContent(fact.label) { Text(fact.value).textSelection(.enabled) }
                } }
            }
            list("browser.links", a.links)
            list("browser.emails", a.emails)
            list("browser.phones", a.phoneNumbers)
            list("browser.dates", a.dates)
            list("browser.barcodes", a.barcodes)
            if !a.text.isEmpty {
                DisclosureGroup(L10n.t("browser.text")) {
                    Text(a.text).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(L10n.t("browser.copyText")) { model.copyText(a.text) }
                }
            }
            row("browser.engine", L10n.t(a.engine.titleKey))
            AdvancedSections(advanced: a.advanced)
        } else {
            Text(L10n.t("browser.notAnalyzed")).foregroundStyle(.secondary)
        }
        Divider()
        row("browser.date", item.date.formatted(date: .long, time: .standard))
        row("browser.source", L10n.t(item.source.titleKey))
        row("browser.dimensions", "\(item.width) × \(item.height)")
        row("browser.size", ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))
        if let path = item.savedPath { row("browser.savedAt", path) }
    }

    private func row(_ key: String, _ value: String) -> some View {
        LabeledContent(L10n.t(key)) { Text(value).textSelection(.enabled).multilineTextAlignment(.trailing) }
    }

    private func section(_ key: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(L10n.t(key)).font(.headline); content() }
    }

    @ViewBuilder private func list(_ key: String, _ values: [String]) -> some View {
        if !values.isEmpty {
            section(key) { ForEach(values, id: \.self) { Text($0).textSelection(.enabled) } }
        }
    }

    private func action(_ symbol: String, _ key: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol) }
            .help(L10n.t(key)).accessibilityLabel(L10n.t(key))
    }
}
