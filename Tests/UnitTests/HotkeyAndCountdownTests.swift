import XCTest
@testable import MacSnip

@MainActor
final class HotkeyTests: XCTestCase {
    func testDefaultIsControlOptionW() {
        XCTAssertEqual(Shortcut.defaultShortcut.displayString, "⌃⌥W")
        XCTAssertTrue(Shortcut.defaultShortcut.isValid)
        XCTAssertFalse(Shortcut(keyCode: 12, modifiers: Shortcut.shift).isValid)
    }

    func testLocalizedKeyNames() {
        // Special keys are layout independent; character keys resolve to a single visible character.
        XCTAssertEqual(Shortcut(keyCode: 103, modifiers: Shortcut.command).localizedDisplayString, "⌘F11")
        XCTAssertEqual(Shortcut(keyCode: 49, modifiers: Shortcut.command).localizedKeyName, "Space")
        XCTAssertEqual(Shortcut.defaultShortcut.localizedKeyName.count, 1)
    }

    private let defaults = AppSettings().activeShortcuts.bindings

    func testDefaultsAreDistinctAndValid() {
        XCTAssertEqual(HotkeyAction.allCases.count, 13)
        XCTAssertEqual(Set(HotkeyAction.allCases.map { $0.defaultShortcut.keyCode }).count, 13)
        XCTAssertEqual(HotkeyAction.allCases.map { $0.defaultShortcut.localizedDisplayString.count }, Array(repeating: 3, count: 13))
        XCTAssertEqual(HotkeyAction.allCases.map { $0.defaultShortcut.displayString },
                       ["⌃⌥W", "⌃⌥E", "⌃⌥R", "⌃⌥A", "⌃⌥T", "⌃⌥D", "⌃⌥H", "⌃⌥F", "⌃⌥O", "⌃⌥I", "⌃⌥V", "⌃⌥K", "⌃⌥J"])
        XCTAssertEqual(defaults.count, 13)
    }

    func testNoDuplicateRegistration() {
        let backend = MockHotkeyBackend()
        let service = HotkeyService(backend: backend)
        XCTAssertTrue(service.apply(defaults).isEmpty)
        XCTAssertTrue(service.apply(defaults).isEmpty)
        XCTAssertEqual(backend.registerCalls, 13)
        service.unregisterAll()
        XCTAssertTrue(backend.active.isEmpty)
        XCTAssertTrue(service.registered.isEmpty)
    }

    func testConflictKeepsPreviousRegistrationAndOthersWork() {
        let backend = MockHotkeyBackend()
        let service = HotkeyService(backend: backend)
        service.apply(defaults)
        backend.statusForKey[0] = -9878 // eventHotKeyExistsErr
        var changed = defaults
        changed[.window] = Shortcut(keyCode: 0, modifiers: Shortcut.option)
        XCTAssertEqual(service.apply(changed), [.window: .conflict])
        XCTAssertEqual(service.registered[.window], HotkeyAction.window.defaultShortcut)
        XCTAssertEqual(backend.active.count, 13)
    }

    func testTwoActionsCanSwapShortcuts() {
        let service = HotkeyService(backend: MockHotkeyBackend())
        service.apply(defaults)
        var swapped = defaults
        swapped[.window] = HotkeyAction.screen.defaultShortcut
        swapped[.screen] = HotkeyAction.window.defaultShortcut
        XCTAssertTrue(service.apply(swapped).isEmpty)
        XCTAssertEqual(service.registered, swapped)
    }

    func testStatusMapping() {
        XCTAssertNil(HotkeyError.from(status: 0))
        XCTAssertEqual(HotkeyError.from(status: -1), .failed(-1))
    }

    func testEachShortcutTriggersItsActionAndRepeatIsIgnored() {
        let backend = MockHotkeyBackend()
        let service = HotkeyService(backend: backend)
        var fired: [HotkeyAction] = []
        service.onTrigger = { fired.append($0) }
        service.apply(defaults)
        backend.send(31, .pressed)
        backend.send(31, .pressed)
        backend.send(13, .pressed)
        backend.send(31, .released)
        backend.send(31, .pressed)
        XCTAssertEqual(fired, [.extractText, .region, .extractText])
    }

    func testSettingsDisableOverrideAndDuplicates() {
        var s = AppSettings()
        s.disabledShortcuts = ["window"]
        s.setShortcut(HotkeyAction.screen.defaultShortcut, for: .region)
        let active = s.activeShortcuts
        XCTAssertNil(active.bindings[.window])
        XCTAssertEqual(active.duplicates, [.screen], "the first action keeps a combination used twice")
        s.setShortcut(HotkeyAction.window.defaultShortcut, for: .window)
        XCTAssertNotNil(s.shortcut(for: .window))
        XCTAssertTrue(s.extraShortcuts.isEmpty, "defaults are not stored")
    }

    func testShortcutSettingsSurviveStorageAndOldSettingsGetDefaults() throws {
        var s = AppSettings()
        s.setShortcut(Shortcut(keyCode: 0, modifiers: Shortcut.control), for: .delayed)
        s.disabledShortcuts = ["analyzeClipboard"]
        XCTAssertEqual(SettingsMigrator.decode(try JSONEncoder().encode(s)), s)
        let old = SettingsMigrator.decode(Data(#"{"schemaVersion":3,"autoSave":true}"#.utf8))
        XCTAssertEqual(old.activeShortcuts.bindings.count, 13)
    }

    func testModelRefusesShortcutOfAnotherAction() {
        let model = SettingsModel(repository: MemorySettingsRepository(), bookmarks: StubBookmarks(),
                                  launchService: StubLaunch(), permissions: StubPermissions())
        model.setShortcut(HotkeyAction.window.defaultShortcut, for: .screen)
        XCTAssertNotNil(model.shortcutErrors[.screen])
        XCTAssertEqual(model.settings.shortcut(for: .screen), HotkeyAction.screen.defaultShortcut)
        model.hotkeyApplier = { _ in [.screen: .conflict] }
        model.setShortcut(Shortcut(keyCode: 0, modifiers: Shortcut.control), for: .screen)
        XCTAssertEqual(model.settings.shortcut(for: .screen), HotkeyAction.screen.defaultShortcut)
    }
}

@MainActor
final class CountdownTests: XCTestCase {
    func testTicksAndAccuracy() async throws {
        var ticks: [Int] = []
        let clock = ContinuousClock()
        let start = clock.now
        try await CountdownService().run(seconds: 5, tickInterval: .milliseconds(40)) { ticks.append($0) }
        let elapsed = clock.now - start
        XCTAssertEqual(ticks, [5, 4, 3, 2, 1, 0])
        XCTAssertGreaterThanOrEqual(elapsed, .milliseconds(200))
        XCTAssertLessThan(elapsed, .milliseconds(450))
    }

    func testCancellation() async {
        let task = Task { @MainActor in
            try await CountdownService().run(seconds: 60, tickInterval: .seconds(1)) { _ in }
        }
        task.cancel()
        do { try await task.value; XCTFail("expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
    }
}
