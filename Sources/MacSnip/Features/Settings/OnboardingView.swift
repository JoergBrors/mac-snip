import SwiftUI

struct OnboardingView: View {
    @ObservedObject var model: SettingsModel
    let onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "scissors").font(.system(size: 34)).foregroundStyle(.tint)
                Text(L10n.t("onboarding.title")).font(.title.bold())
            }
            Text(L10n.t("onboarding.intro", model.settings.shortcut.localizedDisplayString))
            VStack(alignment: .leading, spacing: 6) {
                Label(L10n.t("onboarding.why"), systemImage: "rectangle.dashed.badge.record")
                Text(L10n.t("permission.explain")).font(.callout).foregroundStyle(.secondary)
                Text(L10n.t("onboarding.local")).font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Image(systemName: model.permissionState == .granted ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(model.permissionState == .granted ? .green : .secondary)
                Text(status)
            }
            if model.permissionState != .granted {
                Text(L10n.t("permission.restartHint")).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            HStack {
                Button(L10n.t("permission.openSettings")) { model.openPrivacySettings() }
                Button(L10n.t("permission.refresh")) { model.refreshSystemState() }
            }
            HStack {
                Spacer()
                Button(L10n.t("onboarding.later"), action: onFinish)
                Button(L10n.t("permission.request")) { model.requestPermission() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.permissionState == .granted)
                if model.permissionState == .granted {
                    Button(L10n.t("onboarding.done"), action: onFinish)
                }
            }
        }
        .padding(24)
        .frame(width: 520, height: 440)
    }

    private var status: String {
        switch model.permissionState {
        case .granted: L10n.t("permission.granted")
        case .notDetermined: L10n.t("permission.notDetermined")
        case .denied: L10n.t("permission.denied")
        case .revoked: L10n.t("permission.revoked")
        }
    }
}
