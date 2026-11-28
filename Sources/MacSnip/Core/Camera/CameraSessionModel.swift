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

    private let provider: CameraProviding
    private let countdown: Countdowning
    private let tick: Duration
    private let remembered: () -> String?
    private let remember: (String) -> Void
    /// Exports, records and analyzes a shot; returns the saved file, if any.
    var process: (CameraShot, _ batch: Bool) async -> URL? = { _, _ in nil }
    private var captureTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    /// Changes with every open, close and device switch; late results of an earlier session are dropped.
    private var generation = 0

    init(provider: CameraProviding, countdown: Countdowning = CountdownService(), tick: Duration = .seconds(1),
         remembered: @escaping () -> String? = { nil }, remember: @escaping (String) -> Void = { _ in }) {
        self.provider = provider
        self.countdown = countdown
        self.tick = tick
        self.remembered = remembered
        self.remember = remember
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
        provider.observeDevices { [weak self] in Task { @MainActor in await self?.devicesChanged() } }
        devices = provider.devices()
        await start(CameraSelection.choose(from: devices, remembered: remembered()))
    }

    func select(_ id: String) async {
        guard isOpen, !isBusy, id != selected?.id, let device = devices.first(where: { $0.id == id }) else { return }
        remember(id)
        await start(device)
    }

    /// Starts the selected camera again after a failure.
    func retry() async {
        guard case .failed = state else { return }
        await start(selected)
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
        do {
            let result = try await provider.start(deviceID: device.id)
            guard session == generation else {
                if state == .closed { await provider.stop() } // closed while starting: release again
                return
            }
            capabilities = result
            state = .ready
            updateLiveReading()
        } catch {
            if session == generation { state = .failed(L10n.t("camera.error.start")) }
        }
    }

    func devicesChanged() async {
        guard isOpen, state != .permissionDenied, state != .requestingPermission else { return }
        devices = provider.devices()
        if let selected, devices.contains(selected) {
            if case .failed = state { await start(selected) }
            return
        }
        await start(CameraSelection.choose(from: devices, remembered: remembered()))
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
