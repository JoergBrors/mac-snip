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

    func testNoDuplicateRegistration() throws {
        let backend = MockHotkeyBackend()
        let service = HotkeyService(backend: backend)
        try service.register(.defaultShortcut)
        try service.register(.defaultShortcut)
        XCTAssertEqual(backend.registerCalls, 1)
        service.unregister()
        XCTAssertTrue(backend.active.isEmpty)
    }

    func testConflictKeepsPreviousRegistration() throws {
        let backend = MockHotkeyBackend()
        let service = HotkeyService(backend: backend)
        try service.register(.defaultShortcut)
        backend.statusForKey[0] = -9878 // eventHotKeyExistsErr
        XCTAssertThrowsError(try service.register(Shortcut(keyCode: 0, modifiers: Shortcut.option))) {
            XCTAssertEqual($0 as? HotkeyError, .conflict)
        }
        XCTAssertEqual(service.registeredShortcut, .defaultShortcut)
        XCTAssertEqual(Array(backend.active.values), [13])
    }

    func testStatusMapping() {
        XCTAssertNil(HotkeyError.from(status: 0))
        XCTAssertEqual(HotkeyError.from(status: -1), .failed(-1))
    }

    func testKeyRepeatIgnored() {
        let backend = MockHotkeyBackend()
        let service = HotkeyService(backend: backend)
        var count = 0
        service.onTrigger = { count += 1 }
        backend.eventHandler?(.pressed)
        backend.eventHandler?(.pressed)
        XCTAssertEqual(count, 1)
        backend.eventHandler?(.released)
        backend.eventHandler?(.pressed)
        XCTAssertEqual(count, 2)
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
