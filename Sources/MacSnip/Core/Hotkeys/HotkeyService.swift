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
    /// Delivers presses and releases with the token of the registration.
    var eventHandler: ((Int, HotkeyEvent) -> Void)? { get set }
    /// Returns (status, token). `token` is only valid when status == 0.
    func register(keyCode: UInt32, modifiers: UInt32) -> (status: Int32, token: Int)
    func unregister(token: Int)
}

@MainActor
protocol HotkeyServicing: AnyObject {
    var onTrigger: ((HotkeyAction) -> Void)? { get set }
    var registered: [HotkeyAction: Shortcut] { get }
    /// Makes exactly these shortcuts active and returns the actions that could not be registered.
    @discardableResult func apply(_ bindings: [HotkeyAction: Shortcut]) -> [HotkeyAction: HotkeyError]
    func unregisterAll()
}

/// Registers system-wide shortcuts via Carbon `RegisterEventHotKey`.
/// This API needs no Accessibility permission and does not observe other key presses.
@MainActor
final class HotkeyService: HotkeyServicing {
    private let backend: HotkeyBackend
    private var tokens: [HotkeyAction: Int] = [:]
    private var down: Set<Int> = []
    private(set) var registered: [HotkeyAction: Shortcut] = [:]
    var onTrigger: ((HotkeyAction) -> Void)?

    init(backend: HotkeyBackend) {
        self.backend = backend
        backend.eventHandler = { [weak self] token, event in self?.handle(token, event) }
    }

    /// Unchanged registrations are kept (no duplicates). If a changed shortcut cannot be registered, the
    /// previous one of that action is restored.
    @discardableResult
    func apply(_ bindings: [HotkeyAction: Shortcut]) -> [HotkeyAction: HotkeyError] {
        var errors: [HotkeyAction: HotkeyError] = [:]
        let changed = HotkeyAction.allCases.filter { registered[$0] != bindings[$0] }
        let previous = registered
        // Free all changing combinations first, so that two actions can swap theirs.
        for action in changed { release(action) }
        for action in changed {
            guard let shortcut = bindings[action] else { continue }
            if let error = register(shortcut, for: action) { errors[action] = error }
        }
        for action in errors.keys {
            if let old = previous[action], !registered.values.contains(old) { _ = register(old, for: action) }
        }
        return errors
    }

    func unregisterAll() {
        HotkeyAction.allCases.forEach(release)
    }

    private func register(_ shortcut: Shortcut, for action: HotkeyAction) -> HotkeyError? {
        guard shortcut.isValid else { return .invalidShortcut }
        if registered.values.contains(shortcut) { return .conflict }
        let result = backend.register(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        if let error = HotkeyError.from(status: result.status) { return error }
        tokens[action] = result.token
        registered[action] = shortcut
        return nil
    }

    private func release(_ action: HotkeyAction) {
        if let token = tokens.removeValue(forKey: action) {
            backend.unregister(token: token)
            down.remove(token)
        }
        registered[action] = nil
    }

    private func handle(_ token: Int, _ event: HotkeyEvent) {
        switch event {
        case .pressed:
            guard !down.contains(token), let action = tokens.first(where: { $0.value == token })?.key else { return }
            down.insert(token) // ignore key repeat
            onTrigger?(action)
        case .released:
            down.remove(token)
        }
    }
}

/// Real Carbon implementation.
@MainActor
final class CarbonHotkeyBackend: HotkeyBackend {
    var eventHandler: ((Int, HotkeyEvent) -> Void)?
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
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr else { return OSStatus(eventNotHandledErr) }
            let token = Int(hotKeyID.id)
            MainActor.assumeIsolated {
                backend.eventHandler?(token, kind == UInt32(kEventHotKeyPressed) ? .pressed : .released)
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
