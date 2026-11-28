import AppKit
import SwiftUI
import XCTest
@testable import MacSnip

/// Renders MacSnip's own views into images (no Screen Recording permission, no screen content).
/// They document the appearance for review; materials and window chrome are not reproduced.
@MainActor
final class InterfaceScreenshotTests: XCTestCase {
    override func tearDown() async throws { L10n.setLanguage(.system) }

    func testScreenshotSelectionOverlay() throws {
        let size = NSSize(width: 640, height: 400)
        let view = SelectionOverlayView(frame: NSRect(origin: .zero, size: size))
        view.screenFrame = NSRect(origin: .zero, size: size)
        view.highlight = NSRect(x: 160, y: 120, width: 320, height: 180)
        view.label = "640 × 360"
        view.labelAnchor = NSPoint(x: 400, y: 200)
        record(try render(view), "selection-overlay")
    }

    func testScreenshotCaptureFrame() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let area = NSRect(x: screen.frame.midX - 150, y: screen.frame.midY - 100, width: 300, height: 200)
        let controller = CaptureFrameController()
        controller.show(around: area, color: .systemBlue)
        defer { controller.hide() }
        let view = try XCTUnwrap(NSApp.windows.compactMap(\.contentView)
            .first { $0.layer?.sublayers?.contains { $0 is CAShapeLayer } == true })
        let shape = try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }.first)
        let crop = try XCTUnwrap(shape.path).boundingBox.insetBy(dx: -40, dy: -40)
        let context = try canvas(crop.size)
        context.translateBy(x: -crop.minX, y: -crop.minY)
        shape.render(in: context)
        record(try XCTUnwrap(context.makeImage()), "capture-frame")
    }

    func testScreenshotCountdown() throws {
        for language in [AppLanguage.de, .en] {
            L10n.setLanguage(language)
            let controller = CountdownPanelController {}
            controller.update(remaining: 5)
            defer { controller.hide() }
            let panel = try XCTUnwrap(NSApp.windows.last { $0 is NSPanel && $0.isVisible })
            record(try render(try XCTUnwrap(panel.contentView)), "countdown-\(language.rawValue)")
        }
    }

    func testScreenshotPreview() throws {
        let controller = PreviewController(encoder: ImageEncodingService()) { _ in }
        controller.show(image: makeImage(width: 520, height: 320, gray: 0.7), fileURL: nil, seconds: 30)
        defer { controller.dismiss() }
        let panel = try XCTUnwrap(NSApp.windows.last { $0 is NSPanel && $0.isVisible })
        record(try render(try XCTUnwrap(panel.contentView)), "preview")
    }

    func testScreenshotOnboardingAndSettings() async throws {
        for language in [AppLanguage.de, .en] {
            let repository = MemorySettingsRepository()
            repository.settings.language = language
            let model = SettingsModel(repository: repository, bookmarks: StubBookmarks(),
                                      launchService: StubLaunch(), permissions: StubPermissions())
            let onboarding = OnboardingView(model: model) {}
            record(try await snapshot(onboarding), "onboarding-\(language.rawValue)")
            let actions = HistoryActions(load: { [] }, clear: {}, remove: { _ in }, copy: { _ in })
            record(try await snapshot(SettingsView(model: model, history: actions)), "settings-\(language.rawValue)")
        }
    }

    // MARK: Rendering

    private func snapshot(_ view: some View) async throws -> CGImage {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled]
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(400))
        return try render(try XCTUnwrap(window.contentView))
    }

    private func canvas(_ size: CGSize) throws -> CGContext {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: 2, y: 2)
        context.setFillColor(NSColor(srgbRed: 0.86, green: 0.87, blue: 0.89, alpha: 1).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        return context
    }

    /// Draws the view on a neutral background, in light appearance for reproducible results.
    private func render(_ view: NSView) throws -> CGImage {
        view.appearance = NSAppearance(named: .aqua)
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let context = try canvas(view.bounds.size)
        context.draw(try XCTUnwrap(bitmap.cgImage), in: view.bounds)
        return try XCTUnwrap(context.makeImage())
    }
}
