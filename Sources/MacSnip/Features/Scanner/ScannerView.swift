import AppKit
import SwiftUI

struct ScannerView: View {
    @ObservedObject var model: ScannerSessionModel
    @ObservedObject var settings: SettingsModel
    let analyze: (ScannedPage) -> Void
    let savePDF: ([ScannedPage]) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            controls.frame(width: 300)
            VStack(spacing: 8) {
                stage.frame(maxWidth: .infinity, maxHeight: .infinity)
                if !model.pages.isEmpty { pageStrip }
            }
        }
        .padding(14)
        .frame(minWidth: 760, minHeight: 540)
    }

    private var controls: some View {
        Form {
            Picker(L10n.t("scan.device"), selection: Binding(
                get: { model.selected?.id ?? "" }, set: { id in Task { await model.select(id) } })) {
                if model.devices.isEmpty { Text(L10n.t("scan.none")).tag("") }
                ForEach(model.devices) { Text("\($0.name) (\($0.providerID.uppercased()))").tag($0.id) }
            }
            Button(L10n.t("scan.search")) { Task { await model.search() } }.disabled(model.isBusy)
            if let capabilities = model.capabilities {
                if !capabilities.sources.isEmpty {
                    Picker(L10n.t("scan.source"), selection: $model.preferences.settings.source) {
                        ForEach(capabilities.sources, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                }
                if !capabilities.modes.isEmpty {
                    Picker(L10n.t("scan.mode"), selection: $model.preferences.settings.mode) {
                        ForEach(capabilities.modes, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                }
                if !capabilities.resolutions.isEmpty {
                    Picker(L10n.t("scan.resolution"), selection: $model.preferences.settings.resolution) {
                        ForEach(capabilities.resolutions, id: \.self) { Text("\($0) dpi").tag(Int?.some($0)) }
                    }
                }
                Picker(L10n.t("scan.paper"), selection: $model.preferences.settings.paper) {
                    ForEach(PaperSize.allCases.filter {
                        $0.fits(capabilities.area(for: model.preferences.settings.source))
                    }, id: \.self) {
                        Text($0.title).tag($0)
                    }
                }
                if capabilities.supportsDuplex {
                    Toggle(L10n.t("scan.duplex"), isOn: $model.preferences.settings.duplex)
                }
                Toggle(L10n.t("scan.rotate"), isOn: $model.preferences.rotate)
                Toggle(L10n.t("scan.straighten"), isOn: $model.preferences.straighten)
                HStack {
                    Button(L10n.t("scan.preview")) { model.scanPreview() }.disabled(!model.canScan)
                    Button(L10n.t("scan.start")) { model.scan() }
                        .buttonStyle(.borderedProminent).disabled(!model.canScan)
                }
            }
            DisclosureGroup(L10n.t("scan.diagnostics")) { diagnostics }
            DisclosureGroup(L10n.t("scan.manual")) { manual }
        }
        .disabled(false)
    }

    private var diagnostics: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(model.problems.sorted { $0.key < $1.key }, id: \.key) { Text("\($0.key.uppercased()): \($0.value)") }
            if let c = model.capabilities {
                Text(c.resolutions.map(String.init).joined(separator: ", ") + " dpi")
                Text((c.sources + c.modes).joined(separator: ", "))
                if let area = c.area(for: model.preferences.settings.source) { Text("\(Int(area.width)) × \(Int(area.height)) mm") }
            }
            Text(L10n.t("scan.diagnostics.note")).foregroundStyle(.secondary)
        }
        .font(.caption).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var manual: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(L10n.t("scan.manual.backend"), text: $settings.settings.scannerBackend)
            TextField(L10n.t("scan.manual.line"), text: $settings.settings.scannerConfigLine)
            Text(L10n.t("scan.manual.help")).font(.caption).foregroundStyle(.secondary)
            Toggle(L10n.t("scan.notify"), isOn: $settings.settings.scanNotifications)
        }
    }

    private var stage: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if let page = model.preview ?? model.pages.last {
                Image(nsImage: NSImage(cgImage: page.box.image, size: .zero)).resizable().scaledToFit().padding(8)
            } else if !model.isBusy {
                Text(L10n.t(model.devices.isEmpty ? "scan.noneHelp" : "scan.empty"))
                    .multilineTextAlignment(.center).padding()
            }
            switch model.state {
            case .searching: busy(L10n.t("scan.searching"))
            case .loadingCapabilities: busy(L10n.t("scan.loading"))
            case .processing: busy(L10n.t("scan.processing"))
            case .scanning(let page, let fraction):
                VStack(spacing: 8) {
                    ProgressView(value: fraction) { Text(L10n.t("scan.scanning", page)) }.frame(width: 220)
                    Button(L10n.t("countdown.cancel")) { model.cancel() }
                }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            case .failed(let message):
                Text(message).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .textSelection(.enabled)
            case .idle, .ready: EmptyView()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func busy(_ text: String) -> some View {
        ProgressView(text).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }

    private var pageStrip: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L10n.t("scan.pages", model.pages.count))
                Spacer()
                Button(L10n.t("scan.clear")) { model.clear() }
                Button(L10n.t("scan.savePDF")) { savePDF(model.pages) }
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(model.pages) { page in
                        VStack(spacing: 2) {
                            Button { analyze(page) } label: {
                                Image(nsImage: NSImage(cgImage: page.box.image, size: .zero))
                                    .resizable().scaledToFit().frame(width: 70, height: 90)
                            }.buttonStyle(.plain).help(L10n.t("camera.openAnalysis"))
                            Button(L10n.t("settings.history.remove")) { model.remove(page.id) }.font(.caption2)
                        }
                    }
                }
            }
        }
    }
}
