import Foundation

protocol SettingsRepository: AnyObject {
    func load() -> AppSettings
    func save(_ settings: AppSettings)
    func loadLastCapture() -> LastCaptureRecord?
    func saveLastCapture(_ record: LastCaptureRecord?)
}

/// Stores settings as a versioned JSON blob in UserDefaults. No screenshot data is ever stored here.
final class UserDefaultsSettingsRepository: SettingsRepository {
    static let settingsKey = "settings.v1"
    static let lastCaptureKey = "lastCapture.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load() -> AppSettings {
        guard let data = defaults.data(forKey: Self.settingsKey) else { return AppSettings() }
        return SettingsMigrator.decode(data)
    }

    func save(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings.validated()) {
            defaults.set(data, forKey: Self.settingsKey)
        }
    }

    func loadLastCapture() -> LastCaptureRecord? {
        defaults.data(forKey: Self.lastCaptureKey).flatMap { try? JSONDecoder().decode(LastCaptureRecord.self, from: $0) }
    }

    func saveLastCapture(_ record: LastCaptureRecord?) {
        if let record, let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: Self.lastCaptureKey)
        } else {
            defaults.removeObject(forKey: Self.lastCaptureKey)
        }
    }
}
