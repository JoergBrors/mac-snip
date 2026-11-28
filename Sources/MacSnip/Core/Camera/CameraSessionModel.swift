import CoreGraphics
import Foundation

/// One picture taken with the camera or imported from a device.
struct CameraShot: Identifiable {
    let id = UUID()
    let box: ImageBox
    /// True when the still pipeline failed and a video frame was used.
    let usedVideoFrame: Bool
    var savedURL: URL?
}

struct LiveReading: Equatable, Sendable {
    var text: String = ""
    var codes: [String] = []
}

/// State of the camera window. The camera runs only between `open` and `close`.
@MainActor
final class CameraSessionModel: ObservableObject {
    enum State: Equatable {
        case closed, requestingPermission, permissionDenied, noCamera, starting, ready
        case countingDown(Int), capturing
        /// The camera stopped sending pictures; waiting for it to come back.
        case interrupted
        case failed(String)
    }

    @Published private(set) var state: State = .closed
    @Published private(set) var devices: [CameraDevice] = []
    @Published private(set) var selected: CameraDevice?
    @Published private(set) var capabilities: CameraCapabilities?
    @Published private(set) var batch: [CameraShot] = []
    @Published var delaySeconds = 0
    @Published var batchMode = false
    @Published var liveEnabled = false { didSet { updateLiveReading() } }
    @Published private(set) var live = LiveReading()
    /// Tells the user that MacSnip changed the camera on its own.
    @Published private(set) var notice: String?

    static let startAttempts = 3
    /// Checks without a picture before the interruption is shown, and between two reconnection attempts.
    static let missesBeforeInterruption = 2
    static let missesBetweenReconnects = 4
    /// After this many automatic restarts of a silent camera MacSnip waits for an event or the user.
    static let maximumReconnects = 3
    private var reconnects = 0
    private let autoReconnect: () -> Bool
    /// The running camera stopped sending pictures.
    var onInterruption: (CameraDevice) -> Void = { _ in }

    private let provider: CameraProviding
    private let countdown: Countdowning
    private let tick: Duration
    private let remembered: () -> String?
    private let remember: (CameraDevice) -> Void
    /// Exports, records and analyzes a shot; returns the saved file, if any.
    var process: (CameraShot, _ batch: Bool) async -> URL? = { _, _ in nil }
    private var captureTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    private var healthTask: Task<Void, Never>?
    private var misses = 0
    private let healthInterval: Duration
    private let retryDelay: Duration
    /// Changes with every open, close and device switch; late results of an earlier session are dropped.
    private var generation = 0

    init(provider: CameraProviding, countdown: Countdowning = CountdownService(), tick: Duration = .seconds(1),
         healthInterval: Duration = .seconds(2), retryDelay: Duration = .seconds(1),
         remembered: @escaping () -> String? = { nil }, remember: @escaping (CameraDevice) -> Void = { _ in },
         autoReconnect: @escaping () -> Bool = { true }) {
        self.provider = provider
        self.countdown = countdown
        self.tick = tick
        self.healthInterval = healthInterval
        self.retryDelay = retryDelay
        self.remembered = remembered
        self.remember = remember
        self.autoReconnect = autoReconnect
    }

    var isOpen: Bool { state != .closed }
    var isBusy: Bool {
        switch state {
        case .countingDown, .capturing: true
        default: false
        }
    }

    /// Called only when the user opens the camera window: asks for permission if needed, then starts.
    func open() async {
        guard state == .closed else { return }
        generation += 1
        let session = generation
        switch provider.authorization() {
        case .authorized: break
        case .notDetermined:
            state = .requestingPermission
            let granted = await provider.requestAccess()
            guard session == generation else { return }
            guard granted else { state = .permissionDenied; return }
        case .denied, .restricted:
            state = .permissionDenied
            return
        }
        state = .starting
        provider.observeDevices { [weak self] event in Task { @MainActor in await self?.handle(event) } }
        devices = provider.devices()
        monitorHealth()
        await start(CameraSelection.choose(from: devices, remembered: remembered()))
    }

    func select(_ id: String) async {
        guard isOpen, !isBusy, id != selected?.id, let device = devices.first(where: { $0.id == id }) else { return }
        remember(device)
        notice = nil
        reconnects = 0
        await start(device)
    }

    /// Starts the selected camera again after a failure.
    func retry() async {
        switch state {
        case .failed, .interrupted:
            reconnects = 0
            await start(selected)
        default: return
        }
    }

    /// The preferred camera is set but macOS does not list it right now.
    var preferredIsMissing: Bool {
        guard let id = remembered() else { return false }
        return !devices.contains { $0.id == id }
    }

    /// Reads the list again on the user's request.
    func rescan() async {
        guard isOpen else { return }
        provider.rescan()
        await devicesChanged()
    }

    func handle(_ event: CameraEvent) async {
        guard isOpen else { return }
        switch event {
        case .devicesChanged: await devicesChanged()
        case .availabilityChanged, .interruptionEnded: await checkHealth()
        case .interrupted: if state == .ready { interrupt() }
        case .runtimeError:
            guard state == .ready || state == .interrupted else { return }
            interrupt()
            await reconnect()
        }
    }

    private func interrupt() {
        guard state != .interrupted else { return }
        state = .interrupted
        if let selected { onInterruption(selected) }
    }

    /// One bounded, automatic restart of the selected camera.
    private func reconnect() async {
        guard autoReconnect(), reconnects < Self.maximumReconnects, let selected else { return }
        reconnects += 1
        await start(selected)
        let session = generation
        guard state == .ready else { return }
        try? await Task.sleep(for: retryDelay) // the first picture takes a moment
        let delivering = await provider.isDelivering()
        if session == generation, state == .ready, !delivering {
            misses = Self.missesBeforeInterruption
            state = .interrupted // still the same interruption: not reported again
        }
    }

    private func start(_ device: CameraDevice?) async {
        generation += 1
        let session = generation
        captureTask?.cancel()
        selected = device
        capabilities = nil
        guard let device else {
            await provider.stop()
            if session == generation { state = .noCamera }
            return
        }
        state = .starting
        misses = 0
        // A wireless camera may need a moment after it appears.
        for attempt in 1...Self.startAttempts {
            do {
                let result = try await provider.start(deviceID: device.id)
                guard session == generation else {
                    if state == .closed { await provider.stop() } // closed while starting: release again
                    return
                }
                capabilities = result
                state = .ready
                updateLiveReading()
                return
            } catch {
                guard session == generation else { return }
                if attempt < Self.startAttempts {
                    try? await Task.sleep(for: retryDelay)
                    guard session == generation else { return }
                }
            }
        }
        state = .failed(L10n.t("camera.error.start"))
    }

    func devicesChanged() async {
        guard isOpen, state != .permissionDenied, state != .requestingPermission else { return }
        let before = devices
        devices = provider.devices()
        let preferred = CameraSelection.choose(from: devices, remembered: remembered())
        if let selected, devices.contains(where: { $0.id == selected.id }) {
            // Return to the preferred camera when it reappears, but never in the middle of a capture.
            if autoReconnect(), let preferred, preferred.id != selected.id, !isBusy,
               !before.contains(where: { $0.id == preferred.id }) {
                notice = L10n.t("camera.notice.returned", preferred.name)
                reconnects = 0
                await start(preferred)
            } else if case .failed = state {
                await start(selected)
            }
            return
        }
        if let lost = selected {
            notice = preferred.map { L10n.t("camera.notice.switched", lost.name, $0.name) }
                ?? L10n.t("camera.notice.lost", lost.name)
        }
        reconnects = 0
        await start(preferred)
    }

    private func monitorHealth() {
        healthTask?.cancel()
        let interval = healthInterval
        healthTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                await self?.checkHealth()
            }
        }
    }

    /// Detects a camera that is listed but silent; no event reports that. Runs only while the window is open.
    func checkHealth() async {
        guard state == .ready || state == .interrupted else { return }
        let session = generation
        let delivering = await provider.isDelivering()
        guard session == generation, state == .ready || state == .interrupted else { return }
        if delivering {
            misses = 0
            reconnects = 0
            if state == .interrupted { state = .ready }
            return
        }
        misses += 1
        if misses >= Self.missesBeforeInterruption { interrupt() }
        if misses >= Self.missesBeforeInterruption + Self.missesBetweenReconnects {
            misses = Self.missesBeforeInterruption
            await reconnect()
        }
    }

    /// Takes a picture now or after the delay. A second call during the countdown cancels it.
    func trigger() {
        if case .countingDown = state {
            captureTask?.cancel()
            state = .ready
            return
        }
        guard state == .ready else { return }
        let session = generation, seconds = delaySeconds, batchShot = batchMode
        if seconds > 0 { state = .countingDown(seconds) } else { state = .capturing }
        captureTask = Task { [weak self] in
            guard let self else { return }
            if seconds > 0 {
                do {
                    try await countdown.run(seconds: seconds, tickInterval: tick) { [weak self] remaining in
                        if remaining > 0, self?.generation == session { self?.state = .countingDown(remaining) }
                    }
                } catch { return }
                guard session == generation, !Task.isCancelled else { return }
                state = .capturing
            }
            await take(session: session, batchShot: batchShot)
        }
    }

    private func take(session: Int, batchShot: Bool) async {
        var shot: CameraShot?
        if capabilities?.photoSize != nil, let data = try? await provider.capturePhoto(),
           let box = ImageBox.decode(data) {
            shot = CameraShot(box: box, usedVideoFrame: false)
        }
        if shot == nil, session == generation, let frame = await provider.latestFrame() {
            shot = CameraShot(box: ImageBox(image: frame), usedVideoFrame: true)
        }
        guard session == generation else { return } // closed or switched meanwhile: drop it
        guard var result = shot else {
            state = .failed(L10n.t("camera.error.capture"))
            return
        }
        result.savedURL = await process(result, batchShot)
        guard session == generation else { return }
        if batchShot { batch.append(result) }
        state = .ready
    }

    func removeFromBatch(_ id: UUID) { batch.removeAll { $0.id == id } }

    /// Releases the camera. Safe to call repeatedly.
    func close() async {
        generation += 1
        captureTask?.cancel()
        liveTask?.cancel()
        liveTask = nil
        healthTask?.cancel()
        healthTask = nil
        notice = nil
        provider.stopObserving()
        state = .closed
        selected = nil
        capabilities = nil
        live = LiveReading()
        batch = []
        await provider.stop()
    }

    /// Reads text and codes from one frame per interval while switched on. Nothing of it is stored.
    private func updateLiveReading() {
        liveTask?.cancel()
        liveTask = nil
        live = LiveReading()
        guard liveEnabled, isOpen else { return }
        liveTask = Task { [weak self] in
            while !Task.isCancelled {
                if let self, state == .ready, let frame = await provider.latestFrame() {
                    let box = ImageBox(image: frame)
                    let reading = await Task.detached(priority: .utility) {
                        LiveReading(text: VisionExtractor.recognizeText(box.image),
                                    codes: BarcodeReader.read(box.image).map { "\($0.symbology): \($0.payload)" })
                    }.value
                    if !Task.isCancelled { live = reading }
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
