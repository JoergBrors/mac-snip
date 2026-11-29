import Foundation

/// Every function that can be started with a global shortcut.
enum HotkeyAction: String, CaseIterable, Codable, Sendable {
    case region, window, screen, allScreens, delayed, repeatLast, openLibrary, searchLibrary, extractText, captureAndAnalyze,
         analyzeClipboard, camera, scanner

    var titleKey: String { "hotkey.\(rawValue)" }

    /// Control+Option+key (kVK_ANSI_* codes).
    var defaultShortcut: Shortcut {
        let code: UInt32 = switch self {
        case .region: 13            // W
        case .window: 14            // E
        case .screen: 15            // R
        case .allScreens: 0         // A
        case .delayed: 17           // T
        case .repeatLast: 2         // D
        case .openLibrary: 4        // H
        case .searchLibrary: 3      // F
        case .extractText: 31       // O
        case .captureAndAnalyze: 34 // I
        case .analyzeClipboard: 9   // V
        case .camera: 40            // K
        case .scanner: 38           // J
        }
        return Shortcut(keyCode: code, modifiers: Shortcut.control | Shortcut.option)
    }

    /// Delay used by the delayed-capture shortcut when no default delay is configured.
    static let fallbackDelay = 5
}

extension AppSettings {
    /// The shortcut of an action, or nil when the user turned it off.
    func shortcut(for action: HotkeyAction) -> Shortcut? {
        if disabledShortcuts.contains(action.rawValue) { return nil }
        if action == .region { return shortcut }
        return extraShortcuts[action.rawValue] ?? action.defaultShortcut
    }

    mutating func setShortcut(_ value: Shortcut, for action: HotkeyAction) {
        disabledShortcuts.removeAll { $0 == action.rawValue }
        if action == .region { shortcut = value }
        else { extraShortcuts[action.rawValue] = value == action.defaultShortcut ? nil : value }
    }

    /// The shortcuts to register. A combination used twice belongs to the first action in `allCases`.
    var activeShortcuts: (bindings: [HotkeyAction: Shortcut], duplicates: [HotkeyAction]) {
        var bindings: [HotkeyAction: Shortcut] = [:]
        var duplicates: [HotkeyAction] = []
        for action in HotkeyAction.allCases {
            guard let value = shortcut(for: action) else { continue }
            if bindings.values.contains(value) { duplicates.append(action) } else { bindings[action] = value }
        }
        return (bindings, duplicates)
    }
}
