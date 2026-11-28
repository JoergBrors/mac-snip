import AppKit
import Combine

/// Observable wrapper around `AppSettings` that persists every change.
@MainActor
final class SettingsModel: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            let valid = settings.validated()
            if valid != settings { settings = valid; return }
            repository.save(valid)
            if valid.language != oldValue.language { L10n.setLanguage(valid.language) }
            if valid.appearance != oldValue.appearance { applyAppearance() }
        }
    }
    @Published var shortcutErrors: [HotkeyAction: String] = [:]
    @Published var folderDisplayPath: String
    @Published var launchStatus: LaunchAtLoginStatus
    @Published var launchError: String?
    @Published var permissionState: PermissionState

    private let repository: SettingsRepository
    private let bookmarks: BookmarkServicing
    private let launchService: LaunchAtLoginServicing
    private let permissions: PermissionsServicing

    /// Registers the shortcuts of the given settings with the system; returns the ones that failed.
    var hotkeyApplier: ((AppSettings) -> [HotkeyAction: HotkeyError])?
    /// Suspends/resumes the global shortcuts while a recorder is capturing key presses.
    var hotkeyRecordingHandler: ((Bool) -> Void)?

    init(repository: SettingsRepository, bookmarks: BookmarkServicing,
         launchService: LaunchAtLoginServicing, permissions: PermissionsServicing) {
        self.repository = repository
        self.bookmarks = bookmarks
        self.launchService = launchService
        self.permissions = permissions
        let loaded = repository.load()
        settings = loaded
        folderDisplayPath = (bookmarks.selectedFolder() ?? StoragePaths.defaultDirectory).path
        launchStatus = launchService.status
        permissionState = permissions.state
        L10n.setLanguage(loaded.language)
    }

    var lastCapture: LastCaptureRecord? {
        get { repository.loadLastCapture() }
        set { repository.saveLastCapture(newValue) }
    }

    func nextSequence() -> Int {
        settings.sequenceCounter += 1
        return settings.sequenceCounter
    }

    func applyAppearance() {
        NSApp?.appearance = switch settings.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    // MARK: Shortcuts

    /// Changes one shortcut. Combinations used by another action or refused by the system are not saved.
    func setShortcut(_ shortcut: Shortcut, for action: HotkeyAction) {
        if let other = HotkeyAction.allCases.first(where: { $0 != action && settings.shortcut(for: $0) == shortcut }) {
            shortcutErrors[action] = L10n.t("hotkey.usedBy", L10n.t(other.titleKey))
            return
        }
        var changed = settings
        changed.setShortcut(shortcut, for: action)
        if let error = hotkeyApplier?(changed)[action] {
            shortcutErrors[action] = error.localizedDescription
            _ = hotkeyApplier?(settings) // keep what was active before
            return
        }
        shortcutErrors[action] = nil
        settings = changed
    }

    func setShortcutEnabled(_ enabled: Bool, for action: HotkeyAction) {
        if enabled {
            var changed = settings
            changed.disabledShortcuts.removeAll { $0 == action.rawValue }
            if let value = changed.shortcut(for: action) { setShortcut(value, for: action) }
        } else {
            settings.disabledShortcuts.append(action.rawValue)
            shortcutErrors[action] = nil
            _ = hotkeyApplier?(settings)
        }
    }

    func resetShortcut(_ action: HotkeyAction) { setShortcut(action.defaultShortcut, for: action) }

    // MARK: Output folder

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.t("folder.choose")
        panel.directoryURL = bookmarks.selectedFolder() ?? StoragePaths.defaultDirectory.deletingLastPathComponent()
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try bookmarks.select(folder: url)
            settings.saveDirectoryPath = url.path
            folderDisplayPath = url.path
        } catch {
            LoggingService.shared.error("Bookmark creation failed")
        }
    }

    func resetFolder() {
        bookmarks.reset()
        settings.saveDirectoryPath = nil
        folderDisplayPath = StoragePaths.defaultDirectory.path
    }

    var currentFolder: URL { bookmarks.selectedFolder() ?? StoragePaths.defaultDirectory }

    func openFolder() {
        let url = currentFolder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    // MARK: Launch at login / permissions

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchService.setEnabled(enabled)
            launchError = nil
        } catch {
            launchError = error.localizedDescription
        }
        launchStatus = launchService.status
    }

    func refreshSystemState() {
        launchStatus = launchService.status
        permissionState = permissions.refresh()
    }

    func requestPermission() { permissionState = permissions.request() }
    func openPrivacySettings() { permissions.openSystemSettings() }
    func openLoginItemsSettings() { SMLoginHelper.openLoginItems() }
}

import ServiceManagement
enum SMLoginHelper {
    @MainActor static func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
}
