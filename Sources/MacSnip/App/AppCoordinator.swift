import AppKit
import Combine
import SwiftUI

/// Composition root: builds the services, wires them together and owns the long-lived UI objects.
@MainActor
final class AppCoordinator {
    let settings: SettingsModel
    private let permissions: PermissionsService
    private let geometry = DisplayGeometryService()
    private let hotkeyBackend = CarbonHotkeyBackend()
    private let hotkey: HotkeyService
    private let clipboard = ClipboardService()
    private let encoder = ImageEncodingService()
    private let library = ImageLibrary()
    private let librarian: LibraryService
    private var clipboardMonitor: ClipboardMonitor!
    private var browserWindow: NSWindow?
    private var aboutWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
    private let notifications = NotificationService()
    private let capture: CaptureCoordinator
    private var menuBar: MenuBarController!
    private var countdownPanel: CountdownPanelController!
    private var preview: PreviewController!
    private let captureFrame = CaptureFrameController()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var recentFiles: [URL] = []

    init() {
        let defaults = UserDefaults.standard
        let bookmarks = BookmarkService(defaults: defaults)
        let permissions = PermissionsService(defaults: defaults)
        self.permissions = permissions
        settings = SettingsModel(repository: UserDefaultsSettingsRepository(defaults: defaults), bookmarks: bookmarks,
                                 launchService: LaunchAtLoginService(), permissions: permissions)
        hotkey = HotkeyService(backend: hotkeyBackend)

        let settingsModel = settings
        let geometry = self.geometry
        let provider: () -> AppSettings = { settingsModel.settings }
        let exporter = ScreenshotExporter(clipboard: clipboard, storage: FileStorageService(), encoder: encoder)
        librarian = LibraryService(library: library, metadata: MetadataFileWriter(),
                                   analyzer: OnDeviceImageAnalyzer(), settings: provider)
        capture = CaptureCoordinator(
            settings: settings, geometry: geometry, permissions: permissions, capturer: SCKCaptureService(),
            regionSelector: RegionSelectionController(geometry: geometry, settings: provider),
            windowSelector: WindowSelectionController(geometry: geometry, settings: provider),
            exporter: exporter, bookmarks: bookmarks, recorder: librarian)
    }

    // MARK: Lifecycle

    func start() {
        ShareFiles.removeAll()
        settings.applyAppearance()
        buildUI()
        wireCapture()
        registerHotkey()
        wireLibrary()
        Task { await loadRecents() }
        if !settings.settings.hasCompletedOnboarding || permissions.refresh() != .granted {
            showOnboarding()
        }
        LoggingService.shared.info("MacSnip started")
    }

    func stop() {
        clipboardMonitor?.setEnabled(false)
        capture.cancel()
        hotkey.unregister()
        hotkeyBackend.shutdown()
    }

    // MARK: Wiring

    private func buildUI() {
        countdownPanel = CountdownPanelController(
            defaults: .standard,
            onCaptureNow: { [weak self] in self?.capture.captureNow() },
            onCancel: { [weak self] in self?.capture.cancel() })
        preview = PreviewController(encoder: encoder) { [weak self] image in self?.copyAgain(image) }
        let librarian = self.librarian
        let sharing = ShareController(encoder: encoder, clipboard: clipboard) { await librarian.analysis(for: $0) }
        preview.sharing = sharing
        preview.textAvailable = { [weak self] in self?.settings.settings.analyzeContent ?? false }
        preview.onSaved = { [weak self] image, url in
            self?.librarian.record(ImageBox(image: image), source: .capture, mode: nil, savedURL: url, date: Date())
        }

        let actions = MenuActions(
            capture: { [weak self] mode in self?.startCapture(mode) },
            setDelay: { [weak self] in self?.settings.settings.delaySeconds = $0 },
            customDelay: { [weak self] in self?.promptCustomDelay() },
            toggleClipboard: { [weak self] in self?.settings.settings.copyToClipboard.toggle() },
            toggleSave: { [weak self] in self?.settings.settings.autoSave.toggle() },
            selectFolder: { [weak self] in self?.settings.chooseFolder() },
            openFolder: { [weak self] in self?.settings.openFolder() },
            openURL: { NSWorkspace.shared.open($0) },
            openLast: { [weak self] in if let u = self?.recentFiles.first { NSWorkspace.shared.open(u) } },
            cancel: { [weak self] in self?.capture.cancel() },
            browser: { [weak self] in self?.showBrowser() },
            settings: { [weak self] in self?.showSettings() },
            about: { [weak self] in self?.showAbout() },
            quit: { NSApp.terminate(nil) })
        menuBar = MenuBarController(model: settings, actions: actions,
                                    recents: { [weak self] in self?.recentFiles ?? [] },
                                    isBusy: { [weak self] in self?.capture.isBusy ?? false })
    }

    private func wireCapture() {
        capture.hooks = CaptureHooks(
            stateChanged: { _ in },
            countdown: { [weak self] remaining in self?.countdownChanged(remaining) },
            highlight: { [weak self] rect in self?.highlightChanged(rect) },
            finished: { [weak self] result in self?.captureFinished(result) },
            failed: { [weak self] error in self?.presentError(error) },
            permissionNeeded: { [weak self] in
                self?.settings.refreshSystemState()
                self?.showOnboarding()
            })
    }

    private func registerHotkey() {
        hotkey.onTrigger = { [weak self] in
            guard let self else { return }
            capture.toggle(defaultMode: settings.settings.defaultMode)
        }
        settings.hotkeyApplier = { [weak self] shortcut in try self?.hotkey.register(shortcut) }
        settings.hotkeyRecordingHandler = { [weak self] recording in
            guard let self else { return }
            if recording { hotkey.unregister() } else { try? hotkey.register(settings.settings.shortcut) }
        }
        do {
            try hotkey.register(settings.settings.shortcut)
        } catch {
            settings.shortcutError = error.localizedDescription
            presentMessage(title: L10n.t("error.hotkeyTitle"), text: error.localizedDescription)
        }
    }

    private func startCapture(_ mode: CaptureMode) {
        if !capture.start(mode: mode) { LoggingService.shared.info("Capture ignored: busy") }
    }

    // MARK: Capture callbacks

    private func countdownChanged(_ remaining: Int?) {
        let s = settings.settings
        menuBar.setCountdown(s.showMenuBarCountdown ? remaining : nil)
        if let remaining, s.showFloatingCountdown, remaining > 0 {
            countdownPanel.update(remaining: remaining)
        } else {
            countdownPanel.hide()
        }
    }

    private func highlightChanged(_ rect: CGRect?) {
        guard let rect else {
            captureFrame.hide()
            countdownPanel.avoidedArea = nil
            return
        }
        let area = CoordinateConverter.quartzToAppKit(rect, primaryHeight: geometry.primaryHeight)
        countdownPanel.avoidedArea = area // set before the countdown window appears
        captureFrame.show(around: area,
                          color: RegionSelectionController.color(hex: settings.settings.borderColorHex))
    }

    private func captureFinished(_ result: CaptureResult) {
        let s = settings.settings
        if s.playSound { Self.playShutter() }
        if let url = result.outcome.savedURL {
            recentFiles.removeAll { $0 == url }
            recentFiles.insert(url, at: 0)
            recentFiles = Array(recentFiles.prefix(10))
        }
        if s.showPreview {
            preview.show(image: result.shot.image, fileURL: result.outcome.savedURL, seconds: s.previewSeconds)
        }
        if s.showNotifications {
            let n = notifications
            let body = result.outcome.savedURL?.lastPathComponent ?? L10n.t("notify.clipboard")
            Task { await n.requestAuthorizationIfNeeded(); await n.post(title: L10n.t("notify.title"), body: body) }
        }
        // One sink failed while the other worked: tell the user why.
        if result.outcome.status == .partial {
            if let e = result.outcome.saveError { presentMessage(title: L10n.t("error.partialSave"), text: e.localizedDescription) }
            if let e = result.outcome.clipboardError { presentMessage(title: L10n.t("error.partialClipboard"), text: e.localizedDescription) }
        }
    }

    private func copyAgain(_ image: CGImage) {
        let encoder = self.encoder
        let clipboard = self.clipboard
        Task {
            do {
                let (png, tiff) = try await Task.detached {
                    (try encoder.encode(image, format: .png, jpegQuality: 1), try encoder.encode(image, format: .tiff, jpegQuality: 1))
                }.value
                try clipboard.copyImage(png: png, tiff: tiff)
            } catch { presentError(error) }
        }
    }

    private func loadRecents() async {
        let items = await library.all()
        recentFiles = Array(items.compactMap { $0.savedPath.map { URL(fileURLWithPath: $0) } }
            .filter { FileManager.default.fileExists(atPath: $0.path) }.prefix(10))
    }

    // MARK: Image library

    private func wireLibrary() {
        clipboardMonitor = ClipboardMonitor(
            isOwnChange: { [weak self] in self?.clipboard.ownChangeCount == $0 },
            onImage: { [weak self] image in
                self?.librarian.record(image, source: .clipboard, mode: nil, savedURL: nil, date: Date())
            })
        // Fires with the current value first, then on every change.
        settings.$settings
            .map { [$0.libraryEnabled && $0.clipboardHistoryEnabled ? 1 : 0, $0.libraryMaxItems,
                    $0.libraryMaxMegabytes, $0.historyRetentionDays] }
            .removeDuplicates()
            .sink { [weak self] values in
                self?.clipboardMonitor.setEnabled(values[0] == 1)
                // @Published emits before the value is stored: apply the limits on the next turn.
                Task { @MainActor [weak self] in await self?.librarian.enforceLimits() }
            }
            .store(in: &cancellables)
        var reported = false
        librarian.onMetadataError = { [weak self] error in
            guard !reported else { return } // once per session; the screenshot itself was saved
            reported = true
            self?.presentMessage(title: L10n.t("error.metadataTitle"), text: error.localizedDescription)
        }
    }

    private func showBrowser() {
        if browserWindow == nil {
            let librarian = self.librarian
            let sharing = ShareController(encoder: encoder, clipboard: clipboard) { await librarian.analysis(for: $0) }
            let model = LibraryBrowserModel(library: library, librarian: librarian, clipboard: clipboard,
                                            encoder: encoder, sharing: sharing)
            let view = LibraryBrowserView(model: model, settings: settings)
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.setContentSize(NSSize(width: 1040, height: 660))
            w.isReleasedWhenClosed = false
            w.center()
            browserWindow = w
        }
        browserWindow?.title = L10n.t("browser.title")
        NSApp.activate()
        browserWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Windows & dialogs

    private func showSettings() {
        settings.refreshSystemState()
        if settingsWindow == nil {
            let library = self.library
            let monitor = clipboardMonitor
            let actions = HistoryActions(
                usage: {
                    let items = await library.all()
                    return LibraryUsage(count: items.count, bytes: items.reduce(0) { $0 + $1.byteSize },
                                        diskCapacity: await library.diskCapacity())
                },
                clear: { await library.clear() },
                openBrowser: { [weak self] in self?.showBrowser() },
                pasteboardAccess: { monitor?.access ?? .allowed })
            let view = SettingsView(model: settings, history: actions)
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = L10n.t("menu.settings")
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            settingsWindow = w
        }
        settingsWindow?.title = L10n.t("menu.settings")
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showAbout() {
        if aboutWindow?.isVisible != true {
            // A fresh view each time: the game never keeps running in a closed window.
            let controller = NSHostingController(rootView: AboutView())
            controller.sizingOptions = [.preferredContentSize] // the window grows with the game
            let w = NSWindow(contentViewController: controller)
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w,
                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.aboutWindow?.contentViewController = nil
                    self?.aboutWindow = nil
                }
            }
            aboutWindow = w
        }
        aboutWindow?.title = L10n.t("menu.about")
        NSApp.activate()
        aboutWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        if onboardingWindow == nil {
            let view = OnboardingView(model: settings) { [weak self] in
                self?.settings.settings.hasCompletedOnboarding = true
                self?.onboardingWindow?.close()
                self?.onboardingWindow = nil
            }
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "MacSnip"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            onboardingWindow = w
        }
        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    private func promptCustomDelay() {
        let alert = NSAlert()
        alert.messageText = L10n.t("customDelay.title")
        alert.informativeText = L10n.t("customDelay.text", CaptureDelay.range.upperBound)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 120, height: 24))
        field.stringValue = String(settings.settings.delaySeconds)
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.t("common.ok"))
        alert.addButton(withTitle: L10n.t("common.cancel"))
        NSApp.activate()
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn, let value = Int(field.stringValue.trimmingCharacters(in: .whitespaces)) {
            settings.settings.delaySeconds = CaptureDelay.clamp(value)
        }
    }

    private func presentError(_ error: Error) {
        presentMessage(title: L10n.t("error.captureTitle"), text: error.localizedDescription)
    }

    private func presentMessage(title: String, text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: L10n.t("common.ok"))
        NSApp.activate()
        alert.runModal()
    }

    private static func playShutter() {
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        let sound = FileManager.default.fileExists(atPath: path)
            ? NSSound(contentsOfFile: path, byReference: true) : NSSound(named: "Pop")
        sound?.play()
    }
}
