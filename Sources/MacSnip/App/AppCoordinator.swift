import AppKit
import UniformTypeIdentifiers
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
    private var browserModel: LibraryBrowserModel?
    private var analysisWindow: NSWindow?
    private let analysisModel = AnalysisModel(translator: AppleIntelligenceTranslator())
    private var scannerWindow: NSWindow?
    private var scannerModel: ScannerSessionModel?
    private lazy var imageCapture = ImageCaptureService()
    private var cameraWindow: NSWindow?
    private let cameraService = AVCameraService() // only lists cameras, never starts one
    private lazy var cameraMonitor = CameraMonitor(provider: cameraService)
    private let notifications = NotificationService()
    private var cameraModel: CameraSessionModel?
    private var cameraCloseObserver: NSObjectProtocol?
    private let exporter: ScreenshotExporter
    private let bookmarks: BookmarkService
    private var aboutWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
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
        self.exporter = exporter
        self.bookmarks = bookmarks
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
        Task.detached(priority: .utility) {
            try? await Task.sleep(for: .seconds(3)) // after the app has settled
            VisionExtractor.warmUp()
        }
        LoggingService.shared.info("MacSnip started")
    }

    func stop() {
        clipboardMonitor?.setEnabled(false)
        if let camera = cameraModel { Task { await camera.close() } }
        cameraMonitor.stop()
        scannerModel?.close()
        capture.cancel()
        hotkey.unregisterAll()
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
            perform: { [weak self] action in self?.perform(action) },
            analyzeFile: { [weak self] in self?.analyzeFile() },
            setDelay: { [weak self] in self?.settings.settings.delaySeconds = $0 },
            customDelay: { [weak self] in self?.promptCustomDelay() },
            toggleClipboard: { [weak self] in self?.settings.settings.copyToClipboard.toggle() },
            toggleSave: { [weak self] in self?.settings.settings.autoSave.toggle() },
            selectFolder: { [weak self] in self?.settings.chooseFolder() },
            openFolder: { [weak self] in self?.settings.openFolder() },
            openURL: { NSWorkspace.shared.open($0) },
            rescanCameras: { [weak self] in self?.cameraMonitor.rescan() },
            openLast: { [weak self] in if let u = self?.recentFiles.first { NSWorkspace.shared.open(u) } },
            cancel: { [weak self] in self?.capture.cancel() },
            settings: { [weak self] in self?.showSettings() },
            about: { [weak self] in self?.showAbout() },
            quit: { NSApp.terminate(nil) })
        menuBar = MenuBarController(model: settings, actions: actions,
                                    recents: { [weak self] in self?.recentFiles ?? [] },
                                    isBusy: { [weak self] in self?.capture.isBusy ?? false })
        menuBar.cameraStatus = { [weak self] in
            guard let self, settings.settings.cameraMenuStatus else { return nil }
            if !cameraMonitor.isRunning { cameraMonitor.refresh() }
            let devices = cameraMonitor.devices
            return (CameraStatus.summary(authorization: cameraService.authorization(), devices: devices),
                    devices.map(\.name))
        }
        wireCameraMonitor()
    }

    private func wireCapture() {
        capture.hooks = CaptureHooks(
            stateChanged: { _ in },
            countdown: { [weak self] remaining in self?.countdownChanged(remaining) },
            highlight: { [weak self] rect in self?.highlightChanged(rect) },
            finished: { [weak self] result in self?.captureFinished(result) },
            analyze: { [weak self] shot in self?.showAnalysis(of: ImageBox(image: shot.image)) },
            extractText: { [weak self] shot in self?.extractText(from: shot.image) },
            failed: { [weak self] error in self?.presentError(error) },
            permissionNeeded: { [weak self] in
                self?.settings.refreshSystemState()
                self?.showOnboarding()
            })
    }

    private func registerHotkey() {
        hotkey.onTrigger = { [weak self] action in self?.perform(action) }
        settings.hotkeyApplier = { [weak self] changed in
            self?.hotkey.apply(changed.activeShortcuts.bindings) ?? [:]
        }
        settings.hotkeyRecordingHandler = { [weak self] recording in
            guard let self else { return }
            if recording { hotkey.unregisterAll() } else { hotkey.apply(settings.settings.activeShortcuts.bindings) }
        }
        let active = settings.settings.activeShortcuts
        var errors = hotkey.apply(active.bindings)
        for action in active.duplicates { errors[action] = .conflict }
        guard !errors.isEmpty else { return }
        settings.shortcutErrors = errors.mapValues(\.localizedDescription)
        let lines = HotkeyAction.allCases.compactMap { action in
            errors[action].map { "\(L10n.t(action.titleKey)): \($0.localizedDescription)" }
        }
        presentMessage(title: L10n.t("error.hotkeyTitle"), text: lines.joined(separator: "\n"))
    }

    /// Runs the function of a global shortcut or its menu entry. Capture actions cancel a running capture.
    private func perform(_ action: HotkeyAction) {
        switch action {
        case .region: capture.toggle(mode: settings.settings.defaultMode)
        case .window: capture.toggle(mode: .window)
        case .screen: capture.toggle(mode: .screen)
        case .allScreens: capture.toggle(mode: .allScreens)
        case .repeatLast: capture.toggle(mode: .repeatLast)
        case .delayed:
            let delay = settings.settings.delaySeconds
            capture.toggle(mode: .region, delayOverride: delay > 0 ? delay : HotkeyAction.fallbackDelay)
        case .extractText: capture.toggle(mode: .region, purpose: .extractText)
        case .captureAndAnalyze: capture.toggle(mode: .region, purpose: .analyze)
        case .analyzeClipboard: analyzeClipboard()
        case .camera: openCameraOrCapture()
        case .scanner: openScannerOrScan()
        case .openLibrary: showBrowser()
        case .searchLibrary:
            showBrowser()
            browserModel?.focusSearch()
        }
    }

    // MARK: Scanner

    /// The shortcut opens the scanner window; while it is open and ready, it scans.
    private func openScannerOrScan() {
        if let model = scannerModel, scannerWindow?.isVisible == true {
            NSApp.activate()
            scannerWindow?.makeKeyAndOrderFront(nil)
            model.scan()
            return
        }
        let settingsModel = settings
        let sane = SANEProvider(manual: {
            await MainActor.run {
                SANEManualDevice(backend: settingsModel.settings.scannerBackend,
                                 line: settingsModel.settings.scannerConfigLine)
            }
        })
        let registry = ScannerRegistry(providers: [ImageCaptureProvider(service: imageCapture), sane])
        let s = settings.settings
        let preferences = ScannerSessionModel.Preferences(
            deviceID: s.scannerID,
            settings: ScanSettings(resolution: s.scanResolution, mode: s.scanMode, source: s.scanSource,
                                   paper: s.scanPaperSize, duplex: s.scanDuplex),
            straighten: s.scanStraighten, rotate: s.scanRotate)
        let model = ScannerSessionModel(registry: registry, preferences: preferences) { [weak self] p in
            guard let self else { return }
            var changed = settings.settings
            changed.scannerID = p.deviceID
            changed.scanResolution = p.settings.resolution ?? changed.scanResolution
            changed.scanMode = p.settings.mode ?? ""
            changed.scanSource = p.settings.source ?? ""
            changed.scanPaperSize = p.settings.paper
            changed.scanDuplex = p.settings.duplex
            changed.scanStraighten = p.straighten
            changed.scanRotate = p.rotate
            settings.settings = changed
        }
        model.onPages = { [weak self] pages in
            guard let self else { return }
            for page in pages {
                librarian.record(page.box, source: .scanner, mode: nil, savedURL: nil, date: Date())
            }
            if pages.count == 1, settings.settings.analyzeContent { showAnalysis(of: pages[0].box) }
        }
        model.onFinished = { [weak self] error in
            guard let self, settings.settings.scanNotifications, scannerWindow?.isKeyWindow != true else { return }
            let text = error == nil ? L10n.t("scan.notification.done") : L10n.t("scan.notification.failed")
            Task { await notifications.requestAuthorizationIfNeeded(); await notifications.post(title: "MacSnip", body: text) }
        }
        let view = ScannerView(model: model, settings: settings,
                               analyze: { [weak self] in self?.showAnalysis(of: $0.box) },
                               savePDF: { [weak self] in self?.savePDF($0) })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.title = L10n.t("scan.title")
        window.setContentSize(NSSize(width: 900, height: 660))
        window.isReleasedWhenClosed = false
        window.center()
        scannerWindow = window
        scannerModel = model
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.scannerWindow != nil else { return }
                self.scannerModel?.close()
                self.scannerModel = nil
                self.scannerWindow?.contentViewController = nil
                self.scannerWindow = nil
                self.imageCapture.stop()
            }
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        Task { await model.search() }
    }

    private func savePDF(_ pages: [ScannedPage]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = L10n.t("scan.filename") + " " +
            Date().formatted(.iso8601.year().month().day()) + ".pdf"
        panel.directoryURL = bookmarks.selectedFolder() ?? StoragePaths.defaultDirectory
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { [weak self] in
            let data = await Task.detached(priority: .userInitiated) {
                DocumentProcessor.searchablePDF(pages.map { ($0, DocumentProcessor.recognize($0.box.image)) })
            }.value
            do {
                guard let data else { throw ScannerError.noPages }
                try data.write(to: url, options: .atomic)
            } catch { self?.presentError(error) }
        }
    }

    // MARK: Camera

    /// The shortcut opens the camera window; while it is open, it takes the picture.
    private func openCameraOrCapture() {
        if let model = cameraModel, cameraWindow?.isVisible == true {
            NSApp.activate()
            cameraWindow?.makeKeyAndOrderFront(nil)
            model.trigger()
            return
        }
        let service = AVCameraService()
        let model = CameraSessionModel(
            provider: service, remembered: { [weak self] in self?.settings.settings.cameraID },
            remember: { [weak self] device in
                self?.settings.settings.cameraID = device.id
                self?.settings.settings.cameraName = device.name
            },
            autoReconnect: { [weak self] in self?.settings.settings.cameraAutoReconnect ?? true })
        model.onInterruption = { [weak self] device in
            // In a visible window the interruption is shown there.
            guard let self, cameraWindow?.isKeyWindow != true else { return }
            notifyCamera(L10n.t("camera.notification.interrupted", device.name))
        }
        model.batchMode = settings.settings.cameraBatchMode
        model.delaySeconds = CaptureDelay.isPreset(settings.settings.delaySeconds) ? settings.settings.delaySeconds : 0
        model.process = { [weak self] shot, batch in
            self?.settings.settings.cameraBatchMode = batch
            return await self?.handle(shot.box, source: .camera, batch: batch, usedVideoFrame: shot.usedVideoFrame)
        }
        let view = CameraView(
            model: model, session: service.session,
            onImport: { [weak self] images in self?.imported(images) },
            analyze: { [weak self] shot in self?.showAnalysis(of: shot.box) },
            export: { [weak self] shots in self?.exportInventory(of: shots) },
            openPrivacySettings: { [weak self] in self?.openCameraPrivacySettings() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .resizable]
        window.title = L10n.t("camera.title")
        window.setContentSize(NSSize(width: 760, height: 620))
        window.isReleasedWhenClosed = false
        window.center()
        cameraWindow = window
        cameraModel = model
        // Closing the window releases the camera.
        cameraCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeCamera() }
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        Task { await model.open() }
    }

    /// The monitor runs only while the menu indicator or notifications need it.
    private func wireCameraMonitor() {
        cameraMonitor.onChange = { [weak self] connected, disconnected in
            guard let self else { return }
            // The open, active camera window already shows changes.
            guard cameraWindow?.isKeyWindow != true else { return }
            let phonesOnly = settings.settings.cameraNotifyPhonesOnly
            for device in CameraStatus.notifiable(connected, phonesOnly: phonesOnly) {
                notifyCamera(L10n.t("camera.notification.connected", device.name))
            }
            for device in CameraStatus.notifiable(disconnected, phonesOnly: phonesOnly) {
                notifyCamera(L10n.t("camera.notification.disconnected", device.name))
            }
        }
        settings.$settings
            .map { $0.cameraMenuStatus || $0.cameraNotifications }
            .removeDuplicates()
            .sink { [weak self] needed in
                if needed { self?.cameraMonitor.start() } else { self?.cameraMonitor.stop() }
            }
            .store(in: &cancellables)
    }

    private func notifyCamera(_ text: String) {
        guard settings.settings.cameraNotifications else { return }
        Task { await notifications.post(title: "MacSnip", body: text) }
    }

    private func openCameraPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private var cameraSettings: CameraSettingsContext {
        let notifications = self.notifications
        return CameraSettingsContext(
            monitor: cameraMonitor,
            diagnostics: { [cameraService] in cameraService.diagnostics() },
            requestNotifications: {
                await notifications.requestAuthorizationIfNeeded()
                return await notifications.isAllowed()
            },
            openCameraPrivacy: { [weak self] in self?.openCameraPrivacySettings() },
            openNotificationSettings: {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
                    NSWorkspace.shared.open(url)
                }
            })
    }

    private func closeCamera() {
        if let cameraCloseObserver { NotificationCenter.default.removeObserver(cameraCloseObserver) }
        cameraCloseObserver = nil
        let model = cameraModel
        cameraModel = nil
        cameraWindow?.contentViewController = nil
        cameraWindow = nil
        Task { await model?.close() }
    }

    private func imported(_ images: [ImageBox]) {
        let batch = images.count > 1 || cameraModel?.batchMode == true
        Task {
            for image in images {
                _ = await handle(image, source: .deviceImport, batch: batch, usedVideoFrame: false)
            }
        }
    }

    /// The common path of camera and imported pictures: upright, export, history, preview and analysis.
    private func handle(_ box: ImageBox, source: ImageSource, batch: Bool, usedVideoFrame: Bool) async -> URL? {
        var current = settings.settings
        if batch { current.copyToClipboard = false } // a series must not overwrite the clipboard again and again
        let turn = current.enabledFeatures.contains(.orientation)
        let upright = await Task.detached(priority: .userInitiated) { () -> ImageBox in
            let turns = turn ? Orientation.detect(box.image) : 0
            guard turns != 0, let image = Orientation.rotated(box.image, turns: turns) else { return box }
            return ImageBox(image: image, metadata: box.metadata)
        }.value
        let shot = CapturedImage(image: upright.image, mode: .camera, displayID: 0, date: Date())
        let outcome = await exporter.export(shot, settings: current,
                                            directory: bookmarks.selectedFolder() ?? StoragePaths.defaultDirectory,
                                            sequence: settings.nextSequence())
        librarian.record(upright, source: source, mode: .camera, savedURL: outcome.savedURL, date: shot.date)
        if let error = outcome.saveError ?? outcome.clipboardError { presentError(error) }
        if !batch {
            if current.showPreview {
                preview.show(image: upright.image, fileURL: outcome.savedURL, seconds: current.previewSeconds)
            }
            if current.analyzeContent { showAnalysis(of: upright) }
        }
        if usedVideoFrame { LoggingService.shared.info("Camera used a video frame") }
        return outcome.savedURL
    }

    private func exportInventory(of shots: [CameraShot]) {
        Task {
            var items: [ArchivedImage] = []
            for shot in shots {
                let analysis = await librarian.analysis(for: shot.box)
                items.append(ArchivedImage(
                    id: shot.id, date: analysis.analyzedAt, source: .camera, mode: .camera, width: shot.box.image.width,
                    height: shot.box.image.height, imageFile: "", thumbnailFile: "", byteSize: 0, contentHash: "",
                    savedPath: shot.savedURL?.path, analysis: analysis))
            }
            InventoryExporter.run(items)
        }
    }

    // MARK: On-demand analysis

    private func analyzeClipboard() {
        guard let image = ClipboardMonitor.image(from: .general) else {
            presentMessage(title: L10n.t("analysis.title"), text: L10n.t("analysis.noClipboardImage"))
            return
        }
        showAnalysis(of: image)
    }

    /// Analyzes an image file the user picks, including its metadata.
    private func analyzeFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= ClipboardMonitor.maximumBytes, let data = try? Data(contentsOf: url),
              let box = ImageBox.decode(data) else {
            presentMessage(title: L10n.t("analysis.title"), text: L10n.t("analysis.unreadableFile"))
            return
        }
        showAnalysis(of: box)
    }

    private func showAnalysis(of box: ImageBox) {
        let generation = analysisModel.begin(box.image)
        showAnalysisWindow()
        Task { [weak self] in
            guard let self else { return }
            let analysis = await librarian.analysis(for: box)
            analysisModel.finish(.analysis(analysis), generation: generation)
        }
    }

    /// Recognizes the text on the device and puts it on the clipboard.
    private func extractText(from image: CGImage) {
        let generation = analysisModel.begin(image, content: .recognizing)
        showAnalysisWindow(activate: false) // the user keeps working and pastes with Command+V
        let box = ImageBox(image: image)
        let turn = settings.settings.enabledFeatures.contains(.orientation)
        Task { [weak self] in
            let text = await Task.detached(priority: .userInitiated) {
                let upright = turn ? Orientation.rotated(box.image, turns: Orientation.detect(box.image)) : nil
                return VisionExtractor.recognizeText(upright ?? box.image)
            }.value
            guard let self else { return }
            if !text.isEmpty { // an empty result leaves the clipboard untouched
                do { try clipboard.copyText(text) } catch { presentError(error) }
            }
            analysisModel.finish(.text(text), generation: generation)
        }
    }

    private func showAnalysisWindow(activate: Bool = true) {
        if analysisWindow == nil {
            let sharing = ShareController(encoder: encoder, clipboard: clipboard) { [librarian] in
                await librarian.analysis(for: $0)
            }
            let view = AnalysisView(
                model: analysisModel,
                copy: { [weak self] text in try? self?.clipboard.copyText(text) },
                anonymize: { [weak self] image in
                    guard let self else { return }
                    Task { await Anonymizer(encoder: self.encoder, clipboard: self.clipboard).run(image) }
                },
                share: { [weak self] action, analysis in
                    guard let self, let image = analysisModel.source else { return }
                    let window = analysisWindow
                    Task {
                        await sharing.perform(action, image: ImageBox(image: image), file: nil, analysis: analysis) {
                            window?.contentView
                        }
                    }
                },
                preferredLanguage: { [weak self] in self?.settings.settings.translationLanguage ?? "" },
                rememberLanguage: { [weak self] in self?.settings.settings.translationLanguage = $0 })
            analysisWindow = AnalysisPanel.make(NSHostingController(rootView: view))
        }
        analysisWindow?.title = L10n.t("analysis.title")
        if activate {
            NSApp.activate()
            analysisWindow?.makeKeyAndOrderFront(nil)
        } else {
            analysisWindow?.orderFrontRegardless()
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
            browserModel = model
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
            let view = SettingsView(model: settings, history: actions, camera: cameraSettings)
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
