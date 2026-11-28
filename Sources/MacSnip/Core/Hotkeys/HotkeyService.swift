import Carbon.HIToolbox
import Foundation

enum HotkeyError: Error, Equatable {
    case invalidShortcut
    case conflict
    case failed(Int32)

    /// Maps a Carbon `OSStatus` from RegisterEventHotKey.
    static func from(status: Int32) -> HotkeyError? {
        switch status {
        case 0: nil
        case Int32(eventHotKeyExistsErr): .conflict
        case Int32(eventHotKeyInvalidErr): .invalidShortcut
        default: .failed(status)
        }
    }
}

enum HotkeyEvent { case pressed, released }

/// OS-facing part of the hotkey stack; mocked in tests.
@MainActor
protocol HotkeyBackend: AnyObject {
    var eventHandler: ((HotkeyEvent) -> Void)? { get set }
    /// Returns (status, token). `token` is only valid when status == 0.
    func register(keyCode: UInt32, modifiers: UInt32) -> (status: Int32, token: Int)
    func unregister(token: Int)
}

@MainActor
protocol HotkeyServicing: AnyObject {
    var onTrigger: (() -> Void)? { get set }
    var registeredShortcut: Shortcut? { get }
    func register(_ shortcut: Shortcut) throws
    func unregister()
}

/// Registers one system-wide shortcut via Carbon `RegisterEventHotKey`.
/// This API needs no Accessibility permission and does not observe other key presses.
@MainActor
final class HotkeyService: HotkeyServicing {
    private let backend: HotkeyBackend
    private var token: Int?
    private var isDown = false
    private(set) var registeredShortcut: Shortcut?
    var onTrigger: (() -> Void)?

    init(backend: HotkeyBackend) {
        self.backend = backend
        backend.eventHandler = { [weak self] event in self?.handle(event) }
    }

    /// Registers `shortcut`. Re-registering the same shortcut is a no-op (no duplicates).
    /// If registering a different shortcut fails, the previous registration stays active.
    func register(_ shortcut: Shortcut) throws {
        guard shortcut.isValid else { throw HotkeyError.invalidShortcut }
        if registeredShortcut == shortcut, token != nil { return }

        let old = token
        if old != nil { // free the old combination first so a modifier-only change cannot self-conflict
            backend.unregister(token: old!)
            token = nil
        }
        let result = backend.register(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        if let error = HotkeyError.from(status: result.status) {
            if let previous = registeredShortcut { // restore previous registration
                let restored = backend.register(keyCode: previous.keyCode, modifiers: previous.modifiers)
                if restored.status == 0 { token = restored.token } else { registeredShortcut = nil }
            }
            throw error
        }
        token = result.token
        registeredShortcut = shortcut
        isDown = false
    }

    func unregister() {
        if let t = token { backend.unregister(token: t) }
        token = nil
        registeredShortcut = nil
        isDown = false
    }

    func handle(_ event: HotkeyEvent) {
        switch event {
        case .pressed:
            guard !isDown else { return } // ignore key repeat
            isDown = true
            onTrigger?()
        case .released:
            isDown = false
        }
    }
}

/// Real Carbon implementation.
@MainActor
final class CarbonHotkeyBackend: HotkeyBackend {
    var eventHandler: ((HotkeyEvent) -> Void)?
    private var handlerRef: EventHandlerRef?
    private var refs: [Int: EventHotKeyRef] = [:]
    private var nextID: UInt32 = 1
    private static let signature: OSType = 0x4D53_4E50 // 'MSNP'

    init() {}

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var specs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let kind = GetEventKind(event)
            let backend = Unmanaged<CarbonHotkeyBackend>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated {
                backend.eventHandler?(kind == UInt32(kEventHotKeyPressed) ? .pressed : .released)
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, specs.count, &specs,
                            Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
    }

    func register(keyCode: UInt32, modifiers: UInt32) -> (status: Int32, token: Int) {
        installHandlerIfNeeded()
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref { refs[Int(id)] = ref }
        return (Int32(status), Int(id))
    }

    func unregister(token: Int) {
        if let ref = refs.removeValue(forKey: token) { UnregisterEventHotKey(ref) }
    }

    func shutdown() {
        for (_, ref) in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        if let h = handlerRef { RemoveEventHandler(h); handlerRef = nil }
    }
}

extension Shortcut {
    /// Key name as printed on the *current* keyboard layout (e.g. Y/Z on German keyboards).
    /// Falls back to the US-ANSI name for non-character keys.
    @MainActor var localizedKeyName: String {
        // Function, arrow and other special keys keep their symbolic names.
        if let name = Shortcut.keyNames[keyCode], name.count != 1 || name == "↩" { return name }
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return keyName }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { raw -> OSStatus in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys,
                                  characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return keyName }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? keyName : text.uppercased()
    }

    @MainActor var localizedDisplayString: String { modifierString + localizedKeyName }
}
