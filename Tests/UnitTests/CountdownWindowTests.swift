import AppKit
import XCTest
@testable import MacSnip

final class CountdownPlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    private let second = CGRect(x: 1440, y: 0, width: 1920, height: 1055)
    private let size = CGSize(width: 350, height: 130)

    private func place(_ area: CGRect?, _ preferred: CGPoint? = nil, screens: [CGRect]? = nil) -> CGRect {
        CGRect(origin: CountdownPlacement.origin(size: size, screens: screens ?? [screen], avoiding: area,
                                                 preferred: preferred), size: size)
    }

    func testDefaultIsTopCentre() {
        XCTAssertEqual(place(nil).origin, CGPoint(x: 545, y: 721))
    }

    func testLeavesCaptureAreaFree() {
        for area in [CGRect(x: 400, y: 600, width: 700, height: 275),   // top
                     CGRect(x: 0, y: 140, width: 1440, height: 735),    // all but a strip at the bottom
                     CGRect(x: 400, y: 0, width: 600, height: 875)] {   // full height, room at both sides
            let frame = place(area)
            XCTAssertFalse(frame.intersects(area), "\(area) -> \(frame)")
            XCTAssertTrue(screen.contains(frame))
        }
    }

    func testUsesOtherScreenWhenFirstIsFilled() {
        let frame = place(screen, screens: [screen, second])
        XCTAssertTrue(second.contains(frame), "\(frame)")
    }

    func testChosenPositionKeptUnlessItCoversTheAreaOrIsOffScreen() {
        let chosen = CGPoint(x: 20, y: 30)
        XCTAssertEqual(place(nil, chosen).origin, chosen)
        XCTAssertNotEqual(place(CGRect(x: 0, y: 0, width: 500, height: 300), chosen).origin, chosen)
        XCTAssertNotEqual(place(nil, CGPoint(x: 5000, y: 30)).origin, CGPoint(x: 5000, y: 30))
    }

    func testFullScreenAreaStillShowsTheWindow() {
        XCTAssertTrue(screen.contains(place(screen)))
    }
}

@MainActor
final class CountdownWindowTests: XCTestCase {
    private var suite = ""
    override func setUp() async throws { suite = "MacSnipTests.\(UUID().uuidString)" }
    override func tearDown() async throws { UserDefaults().removePersistentDomain(forName: suite) }

    private func panel() throws -> NSPanel {
        try XCTUnwrap(NSApp.windows.compactMap { $0 as? NSPanel }.last { $0.isVisible })
    }

    func testBackgroundDragsAndDraggedPositionIsRemembered() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let first = CountdownPanelController(defaults: defaults) {}
        first.update(remaining: 9)
        let window = try panel()
        try await Task.sleep(for: .milliseconds(200))
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        // A point near the edge, away from the buttons, belongs to the drag area.
        XCTAssertTrue(view.hitTest(NSPoint(x: 8, y: view.bounds.midY)) is WindowDragView)

        let visible = try XCTUnwrap(NSScreen.main).visibleFrame
        let target = NSPoint(x: visible.minX + 50, y: visible.minY + 60)
        window.setFrameOrigin(target) // what a drag does
        try await Task.sleep(for: .milliseconds(100))
        first.hide()

        let second = CountdownPanelController(defaults: defaults) {}
        second.update(remaining: 5)
        defer { second.hide() }
        XCTAssertEqual(try panel().frame.origin, target)
    }

    func testResultPanelStaysVisibleWhileAnotherAppIsActive() {
        let panel = AnalysisPanel.make(NSViewController(nibName: nil, bundle: nil).withEmptyView())
        defer { panel.close() }
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertEqual(panel.level, .floating)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(panel.collectionBehavior.contains(.fullScreenAuxiliary))
    }

    func testWindowAvoidsTheCaptureArea() throws {
        let visible = try XCTUnwrap(NSScreen.main).visibleFrame
        let area = CGRect(x: visible.minX, y: visible.midY, width: visible.width, height: visible.height / 2)
        let controller = CountdownPanelController {}
        controller.avoidedArea = area
        controller.update(remaining: 5)
        defer { controller.hide() }
        XCTAssertFalse(try panel().frame.intersects(area))
    }
}

private extension NSViewController {
    func withEmptyView() -> NSViewController {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        return self
    }
}
