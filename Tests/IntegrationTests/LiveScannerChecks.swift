import XCTest
@testable import MacSnip

/// Talks to a real scanner. Runs only when `build.noindex/scanner-live.txt` exists with the SANE backend in the first
/// line and its configuration line in the second. A third line `scan` also performs a real flatbed scan.
final class LiveScannerChecks: XCTestCase {
    func testLiveSANEScanner() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build.noindex/scanner-live.txt")
        guard let lines = try? String(contentsOf: file, encoding: .utf8).split(whereSeparator: \.isNewline).map(String.init),
              lines.count >= 2 else { throw XCTSkip("no live scanner configured") }
        var provider = SANEProvider()
        let manual = SANEManualDevice(backend: lines[0], line: lines[1])
        provider.manual = { manual }
        provider.configurationDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: provider.configurationDirectory) }
        let devices = try await provider.discover()
        guard let device = devices.first else {
            throw XCTSkip("no device listed; check that macOS allows the test host access to the local network")
        }
        let capabilities = try await provider.capabilities(of: device)
        print("LIVE device=\(device.name) resolutions=\(capabilities.resolutions) modes=\(capabilities.modes) sources=\(capabilities.sources) area=\(String(describing: capabilities.maximumArea))")
        XCTAssertFalse(capabilities.resolutions.isEmpty)
        guard lines.count > 2, lines[2] == "scan" else { return }
        let settings = ScanSettings(resolution: 75, mode: "Gray", source: "Flatbed").fitted(to: capabilities)
        let pages = try await provider.scan(device, settings: settings) { _, _ in }
        print("LIVE scan pages=\(pages.count) size=\(pages[0].box.image.width)x\(pages[0].box.image.height)")
    }
}
