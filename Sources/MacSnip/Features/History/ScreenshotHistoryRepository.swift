import Foundation

struct HistoryEntry: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var date: Date
    var mode: CaptureMode
    var width: Int
    var height: Int
    var format: ImageFormat
    var filePath: String?
    var status: CaptureStatus
}

/// Pure retention policy (also used by tests).
enum HistoryRetention {
    static func apply(_ entries: [HistoryEntry], maxEntries: Int, retentionDays: Int, now: Date = Date()) -> [HistoryEntry] {
        let cutoff = now.addingTimeInterval(-Double(retentionDays) * 86_400)
        let fresh = entries.filter { $0.date >= cutoff }.sorted { $0.date > $1.date }
        return Array(fresh.prefix(max(maxEntries, 0)))
    }
}

protocol ScreenshotHistoryRepositoryProtocol: Sendable {
    func all() async -> [HistoryEntry]
    func add(_ entry: HistoryEntry, maxEntries: Int, retentionDays: Int) async
    func remove(id: UUID) async
    func clear() async
}

/// Metadata-only JSON store in Application Support. Image data is never kept; clearing the history
/// never deletes screenshot files the user saved.
actor ScreenshotHistoryRepository: ScreenshotHistoryRepositoryProtocol {
    private let fileURL: URL
    private var cache: [HistoryEntry]?

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("MacSnip", isDirectory: true)
            self.fileURL = base.appendingPathComponent("history.json")
        }
    }

    func all() -> [HistoryEntry] { load().sorted { $0.date > $1.date } }

    func add(_ entry: HistoryEntry, maxEntries: Int, retentionDays: Int) {
        var items = load()
        items.append(entry)
        items = HistoryRetention.apply(items, maxEntries: maxEntries, retentionDays: retentionDays)
        store(items)
    }

    func remove(id: UUID) { store(load().filter { $0.id != id }) }
    func clear() { store([]) }

    private func load() -> [HistoryEntry] {
        if let cache { return cache }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let items = (try? Data(contentsOf: fileURL)).flatMap { try? decoder.decode([HistoryEntry].self, from: $0) } ?? []
        cache = items
        return items
    }

    private func store(_ items: [HistoryEntry]) {
        cache = items
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(items).write(to: fileURL, options: .atomic)
        } catch {
            LoggingService.shared.error("History write failed")
        }
    }
}
