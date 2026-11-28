import Foundation

/// A keyboard shortcut expressed with a hardware key code and Carbon modifier flags.
/// Key codes are physical positions, so Control+Option+W is the same key on US and German layouts.
struct Shortcut: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32

    // Carbon modifier masks (cmdKey, shiftKey, optionKey, controlKey).
    static let command: UInt32 = 1 << 8
    static let shift: UInt32 = 1 << 9
    static let option: UInt32 = 1 << 11
    static let control: UInt32 = 1 << 12
    static let modifierMask: UInt32 = command | shift | option | control

    /// kVK_ANSI_W
    static let defaultShortcut = Shortcut(keyCode: 13, modifiers: control | option)

    /// A global shortcut needs at least one of command/option/control.
    var isValid: Bool {
        keyCode < 0x7F && (modifiers & Shortcut.modifierMask) != 0
            && (modifiers & (Shortcut.command | Shortcut.option | Shortcut.control)) != 0
    }

    var modifierString: String {
        var s = ""
        if modifiers & Shortcut.control != 0 { s += "⌃" }
        if modifiers & Shortcut.option != 0 { s += "⌥" }
        if modifiers & Shortcut.shift != 0 { s += "⇧" }
        if modifiers & Shortcut.command != 0 { s += "⌘" }
        return s
    }

    var keyName: String { Shortcut.keyNames[keyCode] ?? "#\(keyCode)" }
    var displayString: String { modifierString + keyName }

    // US-ANSI names for physical key codes (HIToolbox kVK_* values).
    static let keyNames: [UInt32: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J", 40: "K",
        37: "L", 46: "M", 45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T", 32: "U",
        9: "V", 13: "W", 7: "X", 16: "Y", 6: "Z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
        49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        24: "=", 27: "-", 30: "]", 33: "[", 39: "'", 41: ";", 42: "\\", 43: ",", 44: "/", 47: ".", 50: "`",
    ]
}
