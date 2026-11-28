import AppKit
import Carbon.HIToolbox
import XCTest
@testable import MacSnip

/// Uses real system services that need no privacy permission.
@MainActor
final class SystemIntegrationTests: XCTestCase {
    func testRealPasteboardGetsPNGAndTIFF() throws {
        let board = NSPasteboard(name: NSPasteboard.Name("MacSnipTests-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let encoder = ImageEncodingService()
        let image = makeImage()
        try ClipboardService(pasteboard: board).copyImage(
            png: encoder.encode(image, format: .png, jpegQuality: 1),
            tiff: encoder.encode(image, format: .tiff, jpegQuality: 1))
        XCTAssertNotNil(board.data(forType: .png))
        XCTAssertNotNil(board.data(forType: .tiff))
        XCTAssertNotNil(NSImage(pasteboard: board))
    }

    func testEmptyDataDoesNotClearPasteboard() {
        let board = NSPasteboard(name: NSPasteboard.Name("MacSnipTests-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString("keep", forType: .string)
        XCTAssertThrowsError(try ClipboardService(pasteboard: board).copyImage(png: Data(), tiff: Data()))
        XCTAssertEqual(board.string(forType: .string), "keep")
    }

    func testBookmarkSurvivesNewInstance() throws {
        let suite = "MacSnipTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
        try BookmarkService(defaults: defaults).select(folder: dir)
        let restored = BookmarkService(defaults: defaults).selectedFolder()
        XCTAssertEqual(restored?.resolvingSymlinksInPath().path, dir.resolvingSymlinksInPath().path)
    }

    func testCarbonRegistration() throws {
        let backend = CarbonHotkeyBackend()
        defer { backend.shutdown() }
        let service = HotkeyService(backend: backend)
        // An unlikely combination (F11 with all modifiers) to avoid clashing with the developer's setup.
        let all = Shortcut.command | Shortcut.option | Shortcut.control | Shortcut.shift
        let errors = service.apply([.region: Shortcut(keyCode: 103, modifiers: all),
                                    .window: Shortcut(keyCode: 111, modifiers: all)])
        XCTAssertTrue(errors.isEmpty)
        XCTAssertEqual(service.registered.count, 2)
        service.unregisterAll()
    }
}
