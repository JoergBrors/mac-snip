import SwiftUI

struct LibraryUsage: Equatable, Sendable {
    var count = 0
    var bytes: Int64 = 0
    var diskCapacity: Int64 = 0
}

/// Operations the history tab needs; injected by the composition root.
struct HistoryActions {
    var usage: @Sendable () async -> LibraryUsage
    var clear: @Sendable () async -> Void
    var openBrowser: @MainActor () -> Void
    var pasteboardAccess: @MainActor () -> PasteboardAccess
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    let history: HistoryActions
    var camera: CameraSettingsContext?

    var body: some View {
        TabView {
            GeneralTab(model: model)
                .tabItem { Label(L10n.t("settings.general"), systemImage: "gearshape") }
            CaptureTab(model: model)
                .tabItem { Label(L10n.t("settings.capture"), systemImage: "viewfinder") }
            ShortcutsTab(model: model)
                .tabItem { Label(L10n.t("settings.shortcuts"), systemImage: "keyboard") }
            AnalysisTab(model: model)
                .tabItem { Label(L10n.t("settings.analysis"), systemImage: "sparkles") }
            if let camera {
                CameraTab(model: model, monitor: camera.monitor, context: camera)
                    .tabItem { Label(L10n.t("settings.camera"), systemImage: "camera") }
            }
            OutputTab(model: model)
                .tabItem { Label(L10n.t("settings.output"), systemImage: "square.and.arrow.down") }
            HistoryTab(model: model, actions: history)
                .tabItem { Label(L10n.t("settings.history"), systemImage: "clock") }
            PrivacyTab(model: model)
                .tabItem { Label(L10n.t("settings.privacy"), systemImage: "hand.raised") }
        }
        .frame(width: 700, height: 580)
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
            Section {
                Picker(L10n.t("settings.defaultMode"), selection: $model.settings.defaultMode) {
                    ForEach(CaptureMode.screenModes, id: \.self) { Text(L10n.t($0.titleKey)).tag($0) }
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

private struct ShortcutsTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                ForEach(HotkeyAction.allCases, id: \.self) { row($0) }
            }
            Section {
                Text(L10n.t("settings.shortcut.help")).font(.caption).foregroundStyle(.secondary)
                Text(L10n.t("hotkey.help", HotkeyAction.fallbackDelay)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private func row(_ action: HotkeyAction) -> some View {
        let title = L10n.t(action.titleKey)
        let enabled = !model.settings.disabledShortcuts.contains(action.rawValue)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Toggle(title, isOn: Binding(get: { enabled },
                                            set: { model.setShortcutEnabled($0, for: action) }))
                    .toggleStyle(.checkbox)
                Spacer()
                HotkeyRecorder(
                    shortcut: model.settings.shortcut(for: action) ?? action.defaultShortcut,
                    onChange: { model.setShortcut($0, for: action) },
                    onRecordingChanged: { model.hotkeyRecordingHandler?($0) },
                    label: title)
                    .frame(width: 140, height: 24)
                    .disabled(!enabled)
                    .opacity(enabled ? 1 : 0.4)
                Button { model.resetShortcut(action) } label: { Image(systemName: "arrow.uturn.backward") }
                    .help(L10n.t("settings.shortcut.reset"))
                    .accessibilityLabel("\(L10n.t("settings.shortcut.reset")): \(title)")
                    .disabled(model.settings.shortcut(for: action) == action.defaultShortcut)
            }
            if let error = model.shortcutErrors[action] { Text(error).font(.caption).foregroundStyle(.red) }
        }
    }
}

private struct AnalysisTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(L10n.t("settings.library.analyze"), isOn: $model.settings.analyzeContent)
                Text(L10n.t(AppleIntelligenceDescriber.status.titleKey)).font(.caption).foregroundStyle(.secondary)
                Text(L10n.t("settings.analysis.help")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("settings.analysis.measured")) {
                ForEach(AnalysisFeature.allCases.filter { !$0.needsModel }, id: \.self, content: toggle)
            }
            Section(L10n.t("settings.analysis.assumed")) {
                ForEach(AnalysisFeature.allCases.filter(\.needsModel), id: \.self, content: toggle)
                Text(L10n.t("settings.analysis.modelNeeded")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func toggle(_ feature: AnalysisFeature) -> some View {
        Toggle(L10n.t(feature.titleKey), isOn: Binding(
            get: { model.settings.enabledFeatures.contains(feature) },
            set: { on in
                var set = model.settings.enabledFeatures
                if on { set.insert(feature) } else { set.remove(feature) }
                model.settings.analysisFeatures = AnalysisFeature.allCases.filter(set.contains).map(\.rawValue)
            }))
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
    @State private var usage = LibraryUsage()
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section {
                Toggle(L10n.t("settings.library.enable"), isOn: $model.settings.libraryEnabled)
                Text(L10n.t("settings.library.help")).font(.caption).foregroundStyle(.secondary)
                Toggle(L10n.t("settings.library.clipboard"), isOn: $model.settings.clipboardHistoryEnabled)
                    .disabled(!model.settings.libraryEnabled)
                Text(L10n.t("settings.library.clipboardHelp")).font(.caption).foregroundStyle(.secondary)
                if model.settings.libraryEnabled && model.settings.clipboardHistoryEnabled {
                    Text(L10n.t(actions.pasteboardAccess().titleKey)).font(.caption)
                        .foregroundStyle(actions.pasteboardAccess() == .allowed ? Color.secondary : Color.orange)
                }
            }
            Section {
                Toggle(L10n.t("settings.library.analyze"), isOn: $model.settings.analyzeContent)
                Text(L10n.t(AppleIntelligenceDescriber.status.titleKey)).font(.caption).foregroundStyle(.secondary)
                Text(L10n.t("settings.library.analyzeHelp")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("settings.library.storage")) {
                Stepper(value: $model.settings.libraryMaxItems, in: 1...5000, step: 25) {
                    Text(L10n.t("settings.library.maxItems", model.settings.libraryMaxItems))
                }
                Stepper(value: $model.settings.libraryMaxMegabytes, in: 50...100_000, step: 250) {
                    Text(L10n.t("settings.library.maxSize", model.settings.libraryMaxMegabytes))
                }
                Text(L10n.t("settings.library.effective", Self.size(effective),
                            Self.size(LibraryQuota.ceiling(diskCapacity: usage.diskCapacity))))
                    .font(.caption).foregroundStyle(.secondary)
                Stepper(value: $model.settings.historyRetentionDays, in: 1...3650) {
                    Text(L10n.t("settings.history.days", model.settings.historyRetentionDays))
                }
                Text(L10n.t("settings.library.usage", usage.count, Self.size(usage.bytes)))
                HStack {
                    Button(L10n.t("menu.browser")) { actions.openBrowser() }
                    Spacer()
                    Button(L10n.t("settings.history.clear"), role: .destructive) { confirmClear = true }
                        .disabled(usage.count == 0)
                }
                Text(L10n.t("settings.history.clearHelp")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { usage = await actions.usage() }
        .onReceive(NotificationCenter.default.publisher(for: ImageLibrary.didChange).receive(on: RunLoop.main)) { _ in
            Task { usage = await actions.usage() }
        }
        .confirmationDialog(L10n.t("browser.clearConfirm"), isPresented: $confirmClear) {
            Button(L10n.t("settings.history.clear"), role: .destructive) {
                Task { await actions.clear() }
            }
        }
    }

    private var effective: Int64 {
        LibraryQuota.effectiveBytes(requestedMegabytes: model.settings.libraryMaxMegabytes,
                                    diskCapacity: usage.diskCapacity)
    }

    private static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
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
