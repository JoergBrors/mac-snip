import ImageIO
import SwiftUI

/// Operations the history tab needs; injected by the composition root.
struct HistoryActions {
    var load: @Sendable () async -> [HistoryEntry]
    var clear: @Sendable () async -> Void
    var remove: @Sendable (UUID) async -> Void
    var copy: @MainActor (URL) -> Void
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    let history: HistoryActions

    var body: some View {
        TabView {
            GeneralTab(model: model)
                .tabItem { Label(L10n.t("settings.general"), systemImage: "gearshape") }
            CaptureTab(model: model)
                .tabItem { Label(L10n.t("settings.capture"), systemImage: "viewfinder") }
            OutputTab(model: model)
                .tabItem { Label(L10n.t("settings.output"), systemImage: "square.and.arrow.down") }
            HistoryTab(model: model, actions: history)
                .tabItem { Label(L10n.t("settings.history"), systemImage: "clock") }
            PrivacyTab(model: model)
                .tabItem { Label(L10n.t("settings.privacy"), systemImage: "hand.raised") }
        }
        .frame(width: 580, height: 520)
    }
}

private struct GeneralTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(L10n.t("settings.launchAtLogin"), isOn: Binding(
                    get: { model.launchStatus == .enabled || model.launchStatus == .requiresApproval },
                    set: { model.setLaunchAtLogin($0) }))
                Text(launchStatusText).font(.caption).foregroundStyle(.secondary)
                if let e = model.launchError { Text(e).font(.caption).foregroundStyle(.red) }
                if model.launchStatus == .requiresApproval {
                    Button(L10n.t("settings.openLoginItems")) { model.openLoginItemsSettings() }
                }
            }
            Section {
                Toggle(L10n.t("settings.showPreview"), isOn: $model.settings.showPreview)
                Stepper(value: $model.settings.previewSeconds, in: 1...30, step: 1) {
                    Text(L10n.t("settings.previewSeconds", Int(model.settings.previewSeconds)))
                }
                .disabled(!model.settings.showPreview)
                Toggle(L10n.t("settings.playSound"), isOn: $model.settings.playSound)
                Toggle(L10n.t("settings.notifications"), isOn: $model.settings.showNotifications)
                Toggle(L10n.t("settings.menuBarCountdown"), isOn: $model.settings.showMenuBarCountdown)
                Toggle(L10n.t("settings.floatingCountdown"), isOn: $model.settings.showFloatingCountdown)
            }
            Section {
                Picker(L10n.t("settings.language"), selection: $model.settings.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
                }
                Picker(L10n.t("settings.appearance"), selection: $model.settings.appearance) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshSystemState() }
    }

    private var launchStatusText: String {
        switch model.launchStatus {
        case .enabled: L10n.t("launch.enabled")
        case .disabled: L10n.t("launch.disabled")
        case .requiresApproval: L10n.t("launch.requiresApproval")
        case .notFound: L10n.t("launch.notFound")
        }
    }
}

private struct CaptureTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section(L10n.t("settings.shortcut")) {
                HStack {
                    HotkeyRecorder(
                        shortcut: model.settings.shortcut,
                        onChange: { model.setShortcut($0) },
                        onRecordingChanged: { model.hotkeyRecordingHandler?($0) })
                        .frame(width: 170, height: 26)
                    Button(L10n.t("settings.shortcut.reset")) { model.resetShortcut() }
                        .disabled(model.settings.shortcut == .defaultShortcut)
                }
                if let e = model.shortcutError { Text(e).font(.caption).foregroundStyle(.red) }
                Text(L10n.t("settings.shortcut.help")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Picker(L10n.t("settings.defaultMode"), selection: $model.settings.defaultMode) {
                    ForEach(CaptureMode.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
                }
                Picker(L10n.t("settings.delay"), selection: $model.settings.delaySeconds) {
                    ForEach(CaptureDelay.presets, id: \.self) { Text(delayTitle($0)).tag($0) }
                    if !CaptureDelay.isPreset(model.settings.delaySeconds) {
                        Text(delayTitle(model.settings.delaySeconds)).tag(model.settings.delaySeconds)
                    }
                }
                Stepper(value: $model.settings.delaySeconds, in: CaptureDelay.range) {
                    Text(L10n.t("settings.customDelay", model.settings.delaySeconds))
                }
                Picker(L10n.t("settings.delayTiming"), selection: $model.settings.delayTiming) {
                    ForEach(DelayTiming.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
                }
            }
            Section {
                Toggle(L10n.t("settings.includeCursor"), isOn: $model.settings.includeCursor)
                Toggle(L10n.t("settings.includeShadow"), isOn: $model.settings.includeWindowShadow)
                Toggle(L10n.t("settings.rememberRegion"), isOn: $model.settings.rememberLastRegion)
                HStack {
                    Text(L10n.t("settings.overlayOpacity"))
                    Slider(value: $model.settings.overlayOpacity, in: 0.05...0.85)
                }
                ColorPicker(L10n.t("settings.borderColor"), selection: Binding(
                    get: { Color(nsColor: RegionSelectionController.color(hex: model.settings.borderColorHex)) },
                    set: { c in
                        if let rgb = NSColor(c).usingColorSpace(.sRGB) {
                            model.settings.borderColorHex = RGBHex.format(r: rgb.redComponent, g: rgb.greenComponent, b: rgb.blueComponent)
                        }
                    }))
            }
        }
        .formStyle(.grouped)
    }

    private func delayTitle(_ s: Int) -> String {
        s == 0 ? L10n.t("delay.none") : L10n.t("delay.seconds", s)
    }
}

private struct OutputTab: View {
    @ObservedObject var model: SettingsModel
    private let encoder = ImageEncodingService()

    var body: some View {
        Form {
            Section(L10n.t("settings.clipboard")) {
                Toggle(L10n.t("settings.copyToClipboard"), isOn: $model.settings.copyToClipboard)
                Picker(L10n.t("settings.clipboardMode"), selection: $model.settings.clipboardMode) {
                    ForEach(ClipboardMode.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
                }
                .disabled(!model.settings.copyToClipboard)
                if model.settings.clipboardMode != .image {
                    Text(L10n.t("settings.clipboardMode.needsSave")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section(L10n.t("settings.file")) {
                Toggle(L10n.t("settings.autoSave"), isOn: $model.settings.autoSave)
                HStack {
                    Text(model.folderDisplayPath).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.t("settings.chooseFolder")) { model.chooseFolder() }
                    Button(L10n.t("settings.resetFolder")) { model.resetFolder() }
                }
                Picker(L10n.t("settings.format"), selection: $model.settings.format) {
                    ForEach(ImageFormat.allCases.filter { encoder.supports($0) }, id: \.self) { Text($0.title).tag($0) }
                }
                if model.settings.format == .jpeg || model.settings.format == .heic {
                    HStack {
                        Text(L10n.t("settings.jpegQuality"))
                        Slider(value: $model.settings.jpegQuality, in: 0.1...1.0)
                        Text("\(Int(model.settings.jpegQuality * 100))%").monospacedDigit().frame(width: 44)
                    }
                }
                TextField(L10n.t("settings.template"), text: $model.settings.filenameTemplate)
                Text(L10n.t("settings.template.help", FilenameGenerator.tokens.joined(separator: " ")))
                    .font(.caption).foregroundStyle(.secondary)
                Picker(L10n.t("settings.dirStructure"), selection: $model.settings.directoryStructure) {
                    ForEach(DirectoryStructure.allCases, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
                }
                Button(L10n.t("menu.openFolder")) { model.openFolder() }
            }
        }
        .formStyle(.grouped)
    }
}

private struct HistoryTab: View {
    @ObservedObject var model: SettingsModel
    let actions: HistoryActions
    @State private var entries: [HistoryEntry] = []

    var body: some View {
        Form {
            Section {
                Toggle(L10n.t("settings.history.enable"), isOn: $model.settings.historyEnabled)
                Text(L10n.t("settings.history.help")).font(.caption).foregroundStyle(.secondary)
                Stepper(value: $model.settings.historyMaxEntries, in: 1...500, step: 10) {
                    Text(L10n.t("settings.history.max", model.settings.historyMaxEntries))
                }
                Stepper(value: $model.settings.historyRetentionDays, in: 1...3650) {
                    Text(L10n.t("settings.history.days", model.settings.historyRetentionDays))
                }
                HStack {
                    Text(L10n.t("settings.history.count", entries.count)).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.t("settings.history.clear"), role: .destructive) {
                        Task { await actions.clear(); entries = await actions.load() }
                    }
                    .disabled(entries.isEmpty)
                }
                Text(L10n.t("settings.history.clearHelp")).font(.caption).foregroundStyle(.secondary)
            }
            if !entries.isEmpty {
                Section {
                    ForEach(entries) { entry in
                        HistoryRow(entry: entry, copy: actions.copy) {
                            Task { await actions.remove(entry.id); entries = await actions.load() }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { entries = await actions.load() }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    let copy: @MainActor (URL) -> Void
    let remove: () -> Void
    @State private var thumbnail: NSImage?

    private var file: URL? {
        entry.filePath.flatMap { FileManager.default.fileExists(atPath: $0) ? URL(fileURLWithPath: $0) : nil }
    }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let thumbnail { Image(nsImage: thumbnail).resizable().scaledToFit() }
                else { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
            .frame(width: 56, height: 36)
            .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(entry.date.formatted(date: .abbreviated, time: .standard))
                Text("\(L10n.t(entry.mode.titleKey)) · \(entry.width) × \(entry.height) · \(entry.format.title)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            icon("doc.on.doc", "preview.copy") { if let file { copy(file) } }.disabled(file == nil)
            icon("arrow.up.forward.app", "preview.open") { if let file { NSWorkspace.shared.open(file) } }
                .disabled(file == nil)
            icon("folder", "preview.reveal") {
                if let file { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            }
            .disabled(file == nil)
            icon("trash", "settings.history.remove", remove)
        }
        .task(id: entry.id) { thumbnail = file.flatMap(Self.makeThumbnail) }
    }

    private func icon(_ symbol: String, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .help(L10n.t(key))
            .accessibilityLabel(L10n.t(key))
    }

    /// Downsampled decode: never loads the full-resolution bitmap.
    private static func makeThumbnail(_ url: URL) -> NSImage? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 112]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}

private struct PrivacyTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section(L10n.t("settings.privacy.screenRecording")) {
                HStack {
                    Image(systemName: model.permissionState == .granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(model.permissionState == .granted ? .green : .orange)
                    Text(statusText)
                }
                Text(L10n.t("permission.explain")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(L10n.t("permission.request")) { model.requestPermission() }
                        .disabled(model.permissionState == .granted)
                    Button(L10n.t("permission.openSettings")) { model.openPrivacySettings() }
                    Button(L10n.t("permission.refresh")) { model.refreshSystemState() }
                }
                if model.permissionState != .granted {
                    Text(L10n.t("permission.restartHint")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section(L10n.t("settings.privacy.notNeeded")) {
                Text(L10n.t("permission.notNeeded")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshSystemState() }
    }

    private var statusText: String {
        switch model.permissionState {
        case .granted: L10n.t("permission.granted")
        case .notDetermined: L10n.t("permission.notDetermined")
        case .denied: L10n.t("permission.denied")
        case .revoked: L10n.t("permission.revoked")
        }
    }
}
