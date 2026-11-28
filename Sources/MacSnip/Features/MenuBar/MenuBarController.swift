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
    var setDelay: (Int) -> Void
    var customDelay: () -> Void
    var toggleClipboard: () -> Void
    var toggleSave: () -> Void
    var selectFolder: () -> Void
    var openFolder: () -> Void
    var openURL: (URL) -> Void
    var openLast: () -> Void
    var cancel: () -> Void
    var browser: () -> Void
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

        let sc = s.shortcut
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.captureRegion"), key: sc.localizedKeyName.count == 1 ? sc.localizedKeyName.lowercased() : "",
                                     modifiers: modifierFlags(sc)) { [actions] in actions.capture(.region) })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.captureWindow")) { [actions] in actions.capture(.window) })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.captureScreen")) { [actions] in actions.capture(.screen) })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.captureAllScreens")) { [actions] in actions.capture(.allScreens) })
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.repeatLast"), enabled: model.lastCapture != nil) { [actions] in
            actions.capture(.repeatLast)
        })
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
        menu.addItem(ClosureMenuItem(title: L10n.t("menu.browser")) { [actions] in actions.browser() })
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
