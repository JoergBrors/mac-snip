import AppKit
import CoreGraphics

enum PermissionState: Equatable, Sendable {
    case granted
    case notDetermined   // never requested
    case denied          // requested, not granted (may also mean: granted in Settings, restart required)
    case revoked         // was granted earlier, now missing
}

@MainActor
protocol PermissionsServicing: AnyObject {
    var state: PermissionState { get }
    func refresh() -> PermissionState
    /// Triggers the system prompt (first time) and returns the state afterwards.
    @discardableResult func request() -> PermissionState
    func openSystemSettings()
}

@MainActor
final class PermissionsService: PermissionsServicing {
    private let defaults: UserDefaults
    private let wasGrantedKey = "permissions.screenCapture.wasGranted"
    private let requestedKey = "permissions.screenCapture.requested"
    private(set) var state: PermissionState = .notDetermined

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        _ = refresh()
    }

    @discardableResult
    func refresh() -> PermissionState {
        if CGPreflightScreenCaptureAccess() {
            defaults.set(true, forKey: wasGrantedKey)
            state = .granted
        } else if defaults.bool(forKey: wasGrantedKey) {
            state = .revoked
        } else if defaults.bool(forKey: requestedKey) {
            state = .denied
        } else {
            state = .notDetermined
        }
        return state
    }

    @discardableResult
    func request() -> PermissionState {
        defaults.set(true, forKey: requestedKey)
        _ = CGRequestScreenCaptureAccess()
        return refresh()
    }

    func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
