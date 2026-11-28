import AppKit
import XCTest
@testable import MacSnip

/// Automated parts of docs/TESTING.md that need a logged-in session but no privacy permission.
/// Method names carry the checklist numbers; Scripts/checklist.py maps them to the document.
@MainActor
final class ChecklistTests: XCTestCase {
    func testCheck13EscapeClosesRealOverlay() async throws {
        try XCTSkipIf(NSScreen.screens.isEmpty, "no display")
        let controller = RegionSelectionController(geometry: DisplayGeometryService()) { AppSettings() }
        let selection = Task { await controller.selectRegion() }
        let overlays = { NSApp.windows.compactMap { $0 as? SelectionOverlayWindow }.filter(\.isVisible) }
        for _ in 0..<100 where overlays().isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(overlays().count, NSScreen.screens.count, "one overlay per display")
        let window = try XCTUnwrap(overlays().first)
        let escape = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        window.overlayView.keyDown(with: escape)
        let result = await selection.value
        XCTAssertNil(result)
        XCTAssertTrue(overlays().isEmpty)
    }

    func testCheck19EjectedVolumeIsReported() async throws {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let name = "MacSnipCheck-\(UUID().uuidString.prefix(8))"
        let image = work.appendingPathComponent("volume.dmg").path
        let mount = "/Volumes/\(name)"
        defer {
            _ = try? Self.hdiutil(["detach", mount, "-force"])
            try? FileManager.default.removeItem(at: work)
        }
        try XCTSkipIf(try Self.hdiutil(["create", "-size", "12m", "-fs", "HFS+", "-volname", name, image]) != 0,
                      "disk image could not be created")
        try XCTSkipIf(try Self.hdiutil(["attach", image, "-nobrowse"]) != 0, "disk image could not be mounted")

        let request = SaveRequest(
            directory: URL(fileURLWithPath: mount).appendingPathComponent("shots"), structure: .single,
            template: "shot", format: .png,
            context: FilenameContext(date: Date(), sequence: 1, mode: .region, displayID: 1, width: 1, height: 1))
        let saved = try await FileStorageService().save(data: Data([1]), request: request)
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.path))

        XCTAssertEqual(try Self.hdiutil(["detach", mount, "-force"]), 0)
        do {
            _ = try await FileStorageService().save(data: Data([2]), request: request)
            XCTFail("saving to an ejected volume must fail")
        } catch {
            XCTAssertEqual(error as? StorageError, .folderUnavailable(request.directory.path))
        }
    }

    private static func hdiutil(_ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
