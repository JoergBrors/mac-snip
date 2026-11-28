import SwiftUI

/// What the camera settings tab needs; injected by the composition root.
struct CameraSettingsContext {
    var monitor: CameraMonitor
    var diagnostics: @MainActor () -> [CameraDiagnostics]
    var requestNotifications: @MainActor () async -> Bool
    var openCameraPrivacy: @MainActor () -> Void
    var openNotificationSettings: @MainActor () -> Void
}

struct CameraGuidanceList: View {
    let keys: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.t("camera.help.intro")).bold()
            ForEach(keys, id: \.self) { Text("• " + L10n.t($0)) }
        }
        .font(.caption).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
    }
}

struct CameraTab: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var monitor: CameraMonitor
    let context: CameraSettingsContext
    @State private var diagnostics: [CameraDiagnostics] = []
    @State private var showDiagnostics = false
    @State private var notificationsBlocked = false

    var body: some View {
        Form {
            Section(L10n.t("camera.section.status")) {
                Text(CameraStatus.text(CameraStatus.summary(authorization: monitor.authorization,
                                                            devices: monitor.devices)))
                LabeledContent(L10n.t("camera.permission"), value: L10n.t("camera.permission.\(permissionKey)"))
                HStack {
                    Button(L10n.t("camera.rescan")) { refresh() }
                    Button(L10n.t("permission.openSettings")) { context.openCameraPrivacy() }
                }
                let help = CameraStatus.guidance(authorization: monitor.authorization, devices: monitor.devices)
                if !help.isEmpty { CameraGuidanceList(keys: help) }
            }
            Section(L10n.t("camera.section.behaviour")) {
                Picker(L10n.t("camera.preferred"), selection: preferred) {
                    Text(L10n.t("camera.preferred.automatic")).tag("")
                    ForEach(monitor.devices) { Text($0.name).tag($0.id) }
                    if let id = model.settings.cameraID, !monitor.devices.contains(where: { $0.id == id }) {
                        Text(L10n.t("camera.preferred.missing", model.settings.cameraName ?? "?")).tag(id)
                    }
                }
                Toggle(L10n.t("camera.autoReconnect"), isOn: $model.settings.cameraAutoReconnect)
                Toggle(L10n.t("camera.menuStatus"), isOn: $model.settings.cameraMenuStatus)
            }
            Section(L10n.t("camera.section.notifications")) {
                Toggle(L10n.t("camera.notify"), isOn: $model.settings.cameraNotifications)
                Toggle(L10n.t("camera.notify.phonesOnly"), isOn: $model.settings.cameraNotifyPhonesOnly)
                    .disabled(!model.settings.cameraNotifications)
                if notificationsBlocked && model.settings.cameraNotifications {
                    Text(L10n.t("camera.notify.blocked")).font(.caption).foregroundStyle(.orange)
                    Button(L10n.t("permission.openSettings")) { context.openNotificationSettings() }
                }
            }
            Section {
                DisclosureGroup(L10n.t("camera.diagnostics"), isExpanded: $showDiagnostics) {
                    if diagnostics.isEmpty { Text(L10n.t("camera.none")) }
                    ForEach(diagnostics) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).bold()
                            ForEach(entry.rows, id: \.0) { row in LabeledContent(L10n.t(row.0), value: row.1) }
                        }
                        .font(.caption).textSelection(.enabled)
                    }
                    Text(L10n.t("camera.diagnostics.note")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { refresh() }
        .onChange(of: monitor.devices) { diagnostics = context.diagnostics() }
        .task(id: model.settings.cameraNotifications) {
            if model.settings.cameraNotifications { notificationsBlocked = !(await context.requestNotifications()) }
        }
    }

    private var permissionKey: String {
        switch monitor.authorization {
        case .authorized: "granted"
        case .notDetermined: "notRequested"
        case .denied: "denied"
        case .restricted: "restricted"
        }
    }

    private var preferred: Binding<String> {
        Binding(get: { model.settings.cameraID ?? "" }, set: { id in
            var changed = model.settings
            changed.cameraID = id.isEmpty ? nil : id
            changed.cameraName = monitor.devices.first { $0.id == id }?.name
            model.settings = changed
        })
    }

    private func refresh() {
        monitor.rescan()
        diagnostics = context.diagnostics()
    }
}
