import Foundation

/// Watches which cameras macOS lists, without activating any of them. Driven by system events only.
@MainActor
final class CameraMonitor: ObservableObject {
    @Published private(set) var devices: [CameraDevice] = []
    @Published private(set) var authorization: CameraAuthorization = .notDetermined
    private(set) var isRunning = false

    /// Cameras that appeared and disappeared, after the list has settled.
    var onChange: (_ connected: [CameraDevice], _ disconnected: [CameraDevice]) -> Void = { _, _ in }

    private let provider: CameraProviding
    /// A camera that vanishes and returns within this time is not reported (wireless links flap).
    private let settle: Duration
    private var announced: [CameraDevice] = []
    private var pending: Task<Void, Never>?

    init(provider: CameraProviding, settle: Duration = .seconds(3)) {
        self.provider = provider
        self.settle = settle
    }

    /// Starts watching. Cameras already present are not reported.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        provider.observeDevices { [weak self] event in
            guard event == .devicesChanged else { return }
            Task { @MainActor in self?.refresh() }
        }
        read()
        announced = devices
    }

    func stop() {
        isRunning = false
        pending?.cancel()
        pending = nil
        provider.stopObserving()
    }

    /// Reads the current list again.
    func refresh() {
        read()
        guard isRunning else { return }
        pending?.cancel()
        let settle = self.settle
        pending = Task { [weak self] in
            try? await Task.sleep(for: settle)
            guard !Task.isCancelled else { return }
            self?.report()
        }
    }

    /// The user's "refresh list": rebuilds the discovery. macOS alone decides which cameras it offers.
    func rescan() {
        provider.rescan()
        refresh()
    }

    private func read() {
        authorization = provider.authorization()
        let current = provider.devices()
        if current != devices { devices = current }
    }

    private func report() {
        let known = Set(announced.map(\.id)), present = Set(devices.map(\.id))
        let connected = devices.filter { !known.contains($0.id) }
        let disconnected = announced.filter { !present.contains($0.id) }
        announced = devices
        if !connected.isEmpty || !disconnected.isEmpty { onChange(connected, disconnected) }
    }
}

/// What can truthfully be said about camera availability, and what the user may try.
enum CameraStatus {
    enum Summary: Equatable {
        case accessDenied, none, phoneListed, othersOnly(Int)
    }

    static func summary(authorization: CameraAuthorization, devices: [CameraDevice]) -> Summary {
        if authorization == .denied || authorization == .restricted { return .accessDenied }
        if devices.contains(where: { $0.kind == .continuity }) { return .phoneListed }
        return devices.isEmpty ? .none : .othersOnly(devices.filter { $0.kind != .deskView }.count)
    }

    static func text(_ summary: Summary) -> String {
        switch summary {
        case .accessDenied: L10n.t("camera.status.denied")
        case .none: L10n.t("camera.status.none")
        case .phoneListed: L10n.t("camera.status.phone")
        case .othersOnly(let count): L10n.t("camera.status.others", count)
        }
    }

    /// Localization keys of things to check. They are possibilities: macOS does not say why a camera is missing.
    static func guidance(authorization: CameraAuthorization, devices: [CameraDevice]) -> [String] {
        switch authorization {
        case .denied: return ["camera.help.permission"]
        case .restricted: return ["camera.help.restricted"]
        case .authorized, .notDetermined:
            if devices.contains(where: { $0.kind == .continuity }) { return [] }
            return ["camera.help.setting", "camera.help.account", "camera.help.radios", "camera.help.sharing",
                    "camera.help.place", "camera.help.cable", "camera.help.restart", "camera.help.quicktime"]
        }
    }

    /// Cameras worth a notification: Desk View only accompanies its iPhone.
    static func notifiable(_ devices: [CameraDevice], phonesOnly: Bool) -> [CameraDevice] {
        devices.filter { phonesOnly ? $0.kind == .continuity : $0.kind != .deskView }
    }
}
