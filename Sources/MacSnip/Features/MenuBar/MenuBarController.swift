import AppKit

/// NSMenuItem that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, key: String = "", modifiers: NSEvent.ModifierFlags = [], checked: Bool = false,
         enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
        state = checked ? .on : .off
        isEnabled = enabled
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    @objc private func fire() { handler() }
}

struct MenuActions {
    var capture: (CaptureMode) -> Void
    var perform: (HotkeyAction) -> Void
    var analyzeFile: () -> Void
    var setDelay: (Int) -> Void
    var customDelay: () -> Void
    var toggleClipboard: () -> Void
    var toggleSave: () -> Void
    var selectFolder: () -> Void
    var openFolder: () -> Void
    var openURL: (URL) -> Void
    var rescanCameras: () -> Void
    var openLast: () -> Void
    var cancel: () -> Void
    var settings: () -> Void
    var about: () -> Void
    var quit: () -> Void
}

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: SettingsModel
    private let actions: MenuActions
    private let recents: () -> [URL]
    private let isBusy: () -> Bool
    /// Availability and the listed cameras; nil when the indicator is switched off.
    var cameraStatus: () -> (summary: CameraStatus.Summary, names: [String])? = { nil }

    init(model: SettingsModel, actions: MenuActions, recents: @escaping () -> [URL], isBusy: @escaping () -> Bool) {
        self.model = model
        self.actions = actions
        self.recents = recents
        self.isBusy = isBusy
        super.init()
        let image = NSImage(systemSymbolName: "scissors", accessibilityDescription: "MacSnip")
        statusItem.button?.image = image
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.setAccessibilityLabel("MacSnip")
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func setCountdown(_ remaining: Int?) {
        statusItem.button?.title = remaining.map { " \($0)" } ?? ""
    }

    func menuNeedsUpdate(_ menu: NSMenu) { rebuild(menu) }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = model.settings

        let header = NSMenuItem(title: "MacSnip", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        /// Menu entry of an action, showing its global shortcut.
        func entry(_ title: String, _ action: HotkeyAction, enabled: Bool = true,
                   run: @escaping () -> Void) -> NSMenuItem {
            let shortcut = s.shortcut(for: action)
            let key = shortcut?.localizedKeyName ?? ""
            return ClosureMenuItem(title: title, key: key.count == 1 ? key.lowercased() : "",
                                   modifiers: shortcut.map(modifierFlags) ?? [], enabled: enabled, handler: run)
        }
        menu.addItem(entry(L10n.t("menu.captureRegion"), .region) { [actions] in actions.capture(.region) })
        menu.addItem(entry(L10n.t("menu.captureWindow"), .window) { [actions] in actions.capture(.window) })
        menu.addItem(entry(L10n.t("menu.captureScreen"), .screen) { [actions] in actions.capture(.screen) })
        menu.addItem(entry(L10n.t("menu.captureAllScreens"), .allScreens) { [actions] in actions.capture(.allScreens) })
        for action in [HotkeyAction.delayed, .repeatLast, .extractText, .captureAndAnalyze, .analyzeClipboard, .camera, .scanner] {
            menu.addItem(entry(L10n.t(action.titleKey), action,
                               enabled: action != .repeatLast || model.lastCapture != nil) { [actions] in
                actions.perform(action)
            })
        }
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.analyzeFile")) { [actions] in actions.analyzeFile() })
        if let camera = cameraStatus() {
            let item = NSMenuItem(title: CameraStatus.text(camera.summary), action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: camera.summary == .phoneListed ? "iphone"
                : camera.summary == .accessDenied || camera.summary == .none ? "video.slash" : "video",
                                 accessibilityDescription: nil)
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            for name in camera.names {
                let entry = NSMenuItem(title: name, action: nil, keyEquivalent: "")
                entry.isEnabled = false
                submenu.addItem(entry)
            }
            submenu.addItem(ClosureMenuItem(title: L10n.t("camera.rescan")) { [actions] in actions.rescanCameras() })
            submenu.addItem(ClosureMenuItem(title: L10n.t("menu.settings")) { [actions] in actions.settings() })
            item.submenu = submenu
            menu.addItem(item)
        }
        menu.addItem(.separator())

        let delayItem = NSMenuItem(title: L10n.t("menu.delay"), action: nil, keyEquivalent: "")
        let delayMenu = NSMenu()
        for seconds in CaptureDelay.presets {
            let title = seconds == 0 ? L10n.t("delay.none") : L10n.t("delay.seconds", seconds)
            delayMenu.addItem(ClosureMenuItem(title: title, checked: s.delaySeconds == seconds) { [actions] in
                actions.setDelay(seconds)
            })
        }
        let custom = !CaptureDelay.isPreset(s.delaySeconds)
        delayMenu.addItem(ClosureMenuItem(
            title: custom ? L10n.t("menu.customDelayActive", s.delaySeconds) : L10n.t("menu.customDelay"), checked: custom) { [actions] in
            actions.customDelay()
        })
        delayItem.submenu = delayMenu
        menu.addItem(delayItem)
        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem(title: L10n.t("menu.copyToClipboard"), checked: s.copyToClipboard) { [actions] in actions.toggleClipboard() })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.saveToFile"), checked: s.autoSave) { [actions] in actions.toggleSave() })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.selectFolder")) { [actions] in actions.selectFolder() })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.openFolder")) { [actions] in actions.openFolder() })
        menu.addItem(.separator())

        let recent = recents()
        let recentItem = NSMenuItem(title: L10n.t("menu.recent"), action: nil, keyEquivalent: "")
        let recentMenu = NSMenu()
        if recent.isEmpty {
            let none = NSMenuItem(title: L10n.t("menu.recent.none"), action: nil, keyEquivalent: "")
            none.isEnabled = false
            recentMenu.addItem(none)
        } else {
            for url in recent.prefix(10) {
                recentMenu.addItem(ClosureMenuItem(title: url.lastPathComponent) { [actions] in actions.openURL(url) })
            }
        }
        recentItem.submenu = recentMenu
        menu.addItem(recentItem)
        for action in [HotkeyAction.openLibrary, .searchLibrary] {
            let shortcut = s.shortcut(for: action)
            menu.addItem(ClosureMenuItem(
                title: L10n.t(action == .openLibrary ? "menu.browser" : action.titleKey),
                key: shortcut.map { $0.localizedKeyName.count == 1 ? $0.localizedKeyName.lowercased() : "" } ?? "",
                modifiers: shortcut.map(modifierFlags) ?? []) { [actions] in actions.perform(action) })
        }
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.openLast"), enabled: !recent.isEmpty) { [actions] in actions.openLast() })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.cancel"), enabled: isBusy()) { [actions] in actions.cancel() })
        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem(title: L10n.t("menu.settings"), key: ",", modifiers: .command) { [actions] in actions.settings() })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.about")) { [actions] in actions.about() })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.quit"), key: "q", modifiers: .command) { [actions] in actions.quit() })
    }

    private func modifierFlags(_ s: Shortcut) -> NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if s.modifiers & Shortcut.command != 0 { f.insert(.command) }
        if s.modifiers & Shortcut.option != 0 { f.insert(.option) }
        if s.modifiers & Shortcut.control != 0 { f.insert(.control) }
        if s.modifiers & Shortcut.shift != 0 { f.insert(.shift) }
        return f
    }
}
