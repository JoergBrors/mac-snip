import XCTest

/// Permission-dependent GUI tests. Not part of unattended CI; run with `make uitest` on a logged-in Mac.
final class LaunchUITests: XCTestCase {
    @MainActor func testAppLaunches() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningForeground)
        app.terminate()
    }
}
