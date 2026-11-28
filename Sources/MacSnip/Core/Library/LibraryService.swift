import CoreGraphics
import Foundation

@MainActor
protocol ImageRecording: AnyObject {
    /// Records an image without delaying the caller: a metadata file per saved image, library entry when
    /// enabled, and the content analysis afterwards.
    func record(_ image: ImageBox, source: ImageSource, mode: CaptureMode?, savedURL: URL?, date: Date)
}

/// Connects captures and clipboard images with the library, the analyzer and the metadata files.
@MainActor
final class LibraryService: ImageRecording {
    /// Images waiting for analysis keep their pixels in memory, so the queue is bounded.
    static let maximumPending = 8

    private let library: ImageLibraryStoring
    private let metadata: MetadataWriting
    private let analyzer: ImageAnalyzing
    private let settings: () -> AppSettings
    private var tail: Task<Void, Never>?
    private var pending = 0
    /// Recent analyses, so that recording and sharing the same image run the model only once.
    private var analyses: [(image: ImageBox, task: Task<ImageAnalysis, Never>)] = []
    var onMetadataError: (Error) -> Void = { _ in }

    init(library: ImageLibraryStoring, metadata: MetadataWriting, analyzer: ImageAnalyzing,
         settings: @escaping () -> AppSettings) {
        self.library = library
        self.metadata = metadata
        self.analyzer = analyzer
        self.settings = settings
    }

    func limits() async -> LibraryLimits {
        let s = settings()
        let capacity = await library.diskCapacity()
        return LibraryLimits(
            maxItems: s.libraryMaxItems,
            maxBytes: LibraryQuota.effectiveBytes(requestedMegabytes: s.libraryMaxMegabytes, diskCapacity: capacity),
            retentionDays: s.historyRetentionDays)
    }

    func record(_ image: ImageBox, source: ImageSource, mode: CaptureMode?, savedURL: URL?, date: Date) {
        let s = settings()
        let keep = source == .clipboard ? s.libraryEnabled && s.clipboardHistoryEnabled : s.libraryEnabled
        guard keep || savedURL != nil else { return } // nothing is retained for clipboard-only captures
        let analyze = s.analyzeContent && pending < Self.maximumPending
        pending += 1
        let previous = tail
        tail = Task { [weak self] in
            // The basic entries are written immediately; only the analysis waits for its turn.
            await self?.store(image, source: source, mode: mode, savedURL: savedURL, date: date, keep: keep,
                              analyze: analyze, after: previous)
            self?.pending -= 1
        }
    }

    /// The analysis of this image; joins one that is already running.
    func analysis(for image: ImageBox) async -> ImageAnalysis {
        if let entry = analyses.first(where: { $0.image.image === image.image }) { return await entry.task.value }
        let analyzer = self.analyzer, request = analysisRequest
        let task = Task { await analyzer.analyze(image, request: request) }
        analyses.append((image, task))
        if analyses.count > 2 { analyses.removeFirst() } // bounded: each entry keeps an image in memory
        return await task.value
    }

    /// Analyzes a stored image again (browser action).
    func reanalyze(_ item: ArchivedImage, image: ImageBox) async {
        var source = image
        if source.metadata == nil { // the history copy is re-encoded: keep what was read from the original
            source.metadata = item.analysis?.advanced?.fileMetadata
        }
        let analysis = await analyzer.analyze(source, request: analysisRequest)
        await library.setAnalysis(analysis, for: item.id)
        if let path = item.savedPath, FileManager.default.fileExists(atPath: path) {
            await write(URL(fileURLWithPath: path), source: item.source, mode: item.mode, date: item.date,
                        width: item.width, height: item.height, analysis: analysis)
        }
    }

    /// Applies changed limits to the existing library.
    func enforceLimits() async { await library.enforce(await limits()) }

    func waitUntilIdle() async { await tail?.value }

    private var analysisRequest: AnalysisRequest {
        AnalysisRequest(language: languageCode, features: settings().enabledFeatures)
    }

    private var languageCode: String {
        switch settings().language {
        case .system: Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "en"
        case .de: "de"
        case .en: "en"
        }
    }

    private func store(_ image: ImageBox, source: ImageSource, mode: CaptureMode?, savedURL: URL?, date: Date,
                       keep: Bool, analyze: Bool, after previous: Task<Void, Never>?) async {
        if let savedURL {
            await write(savedURL, source: source, mode: mode, date: date, width: image.image.width,
                        height: image.image.height, analysis: nil)
        }
        var item: ArchivedImage?
        if keep {
            item = await library.add(image, source: source, mode: mode, savedPath: savedURL?.path, date: date,
                                     limits: await limits())
        }
        await previous?.value
        guard analyze, item != nil || savedURL != nil else { return }
        let analysis: ImageAnalysis
        if let existing = item?.analysis { analysis = existing }
        else { analysis = await self.analysis(for: image) }
        if let item { await library.setAnalysis(analysis, for: item.id) }
        if let savedURL {
            await write(savedURL, source: source, mode: mode, date: date, width: image.image.width,
                        height: image.image.height, analysis: analysis)
        }
    }

    private func write(_ url: URL, source: ImageSource, mode: CaptureMode?, date: Date, width: Int, height: Int,
                       analysis: ImageAnalysis?) async {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let entry = SavedImageMetadata(
            file: url.lastPathComponent, capturedAt: date, source: source, mode: mode, width: width, height: height,
            format: url.pathExtension.lowercased(), byteSize: Int64(size), analysis: analysis)
        do {
            try await metadata.write(entry, in: url.deletingLastPathComponent())
        } catch {
            LoggingService.shared.error("Metadata file write failed")
            onMetadataError(error)
        }
    }
}
