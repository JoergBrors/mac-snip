import AppKit

/// Entry point. A plain AppKit lifecycle is used (instead of a SwiftUI `App`) because MacSnip is a
/// menu bar agent whose windows are all created on demand by `AppCoordinator`.
@main
@MainActor
enum MacSnipApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // no Dock icon (also declared via LSUIElement)
        withExtendedLifetime(delegate) { app.run() }
    }
}
