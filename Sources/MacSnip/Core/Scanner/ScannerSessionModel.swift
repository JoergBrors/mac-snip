import Foundation

/// State of the scanner window. Devices are searched only when the user opens it or asks again.
@MainActor
final class ScannerSessionModel: ObservableObject {
    enum State: Equatable {
        case idle, searching, loadingCapabilities, ready, processing
        case scanning(page: Int, fraction: Double?)
        case failed(String)
    }

    struct Preferences: Equatable {
        var deviceID: String?
        var settings = ScanSettings()
        var straighten = false
        var rotate = true
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var devices: [ScannerDevice] = []
    @Published private(set) var problems: [String: String] = [:]
    @Published private(set) var selected: ScannerDevice?
    @Published private(set) var capabilities: ScannerCapabilities?
    @Published var preferences: Preferences {
        didSet {
            // A changed source may not hold the chosen paper.
            if let capabilities {
                let fitted = preferences.settings.fitted(to: capabilities)
                if fitted != preferences.settings { preferences.settings = fitted; return }
            }
            remember(preferences)
        }
    }
    @Published private(set) var pages: [ScannedPage] = []
    @Published private(set) var preview: ScannedPage?

    private let registry: ScannerRegistry
    private let remember: (Preferences) -> Void
    /// New pages, already cleaned up.
    var onPages: ([ScannedPage]) -> Void = { _ in }
    var onFinished: (_ error: String?) -> Void = { _ in }
    private var scanTask: Task<Void, Never>?
    private var generation = 0

    init(registry: ScannerRegistry, preferences: Preferences = Preferences(),
         remember: @escaping (Preferences) -> Void = { _ in }) {
        self.registry = registry
        self.preferences = preferences
        self.remember = remember
    }

    var isBusy: Bool {
        switch state {
        case .searching, .loadingCapabilities, .scanning, .processing: true
        default: false
        }
    }
    var canScan: Bool { !isBusy && capabilities != nil }

    func search() async {
        guard !isBusy else { return }
        state = .searching
        generation += 1
        let session = generation
        let found = await registry.discover()
        guard session == generation else { return }
        devices = found.devices
        problems = found.problems
        let wanted = devices.first { $0.id == preferences.deviceID } ?? devices.first
        state = .idle
        if let wanted { await select(wanted.id, remembering: false) } else { selected = nil; capabilities = nil }
    }

    func select(_ id: String, remembering: Bool = true) async {
        guard !isBusy, let device = devices.first(where: { $0.id == id }),
              let provider = registry.provider(for: device) else { return }
        selected = device
        capabilities = nil
        preview = nil
        if remembering { preferences.deviceID = id }
        state = .loadingCapabilities
        generation += 1
        let session = generation
        do {
            let result = try await provider.capabilities(of: device)
            guard session == generation else { return }
            capabilities = result
            preferences.settings = preferences.settings.fitted(to: result)
            state = .ready
        } catch {
            if session == generation { state = .failed(ScannerRegistry.describe(error)) }
        }
    }

    /// A quick scan at the lowest resolution that is shown but not kept.
    func scanPreview() { start(isPreview: true) }
    func scan() { start(isPreview: false) }

    private func start(isPreview: Bool) {
        guard canScan, let device = selected, let provider = registry.provider(for: device),
              let capabilities else { return }
        var settings = preferences.settings
        if isPreview {
            settings.resolution = capabilities.resolutions.min()
            settings.source = capabilities.sources.first { !ScanSettings(source: $0).usesFeeder } ?? settings.source
        }
        settings = settings.resolved(for: capabilities)
        let straighten = preferences.straighten, rotate = preferences.rotate
        generation += 1
        let session = generation
        state = .scanning(page: 1, fraction: nil)
        scanTask = Task { [weak self] in
            do {
                let report: @Sendable (Int, Double?) -> Void = { [weak self] page, fraction in
                    Task { @MainActor in self?.report(session: session, page: page, fraction: fraction) }
                }
                let raw = try await provider.scan(device, settings: settings, progress: report)
                guard let self, session == generation, !Task.isCancelled else { return }
                if isPreview {
                    preview = raw.first
                } else {
                    state = .processing
                    let cleaned = await Task.detached(priority: .userInitiated) {
                        raw.map { DocumentProcessor.process($0, straighten: straighten, rotate: rotate) }
                    }.value
                    guard session == generation, !Task.isCancelled else { return }
                    pages += cleaned
                    onPages(cleaned)
                    onFinished(nil)
                }
                state = .ready
            } catch {
                guard let self, session == generation, !(error is CancellationError) else { return }
                let message = ScannerRegistry.describe(error)
                state = .failed(message)
                onFinished(message)
            }
        }
    }

    private func report(session: Int, page: Int, fraction: Double?) {
        guard session == generation, case .scanning = state else { return }
        state = .scanning(page: page, fraction: fraction)
    }

    func cancel() {
        guard isBusy else { return }
        generation += 1
        scanTask?.cancel()
        scanTask = nil
        state = capabilities == nil ? .idle : .ready
    }

    func remove(_ id: UUID) { pages.removeAll { $0.id == id } }
    func clear() { pages = [] }

    /// Cancels everything and drops the pages.
    func close() {
        cancel()
        generation += 1
        pages = []
        preview = nil
        state = .idle
    }
}
