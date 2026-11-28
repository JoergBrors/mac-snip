import Foundation

protocol BookmarkServicing: Sendable {
    /// Currently selected screenshot folder (nil = default).
    func selectedFolder() -> URL?
    func select(folder: URL) throws
    func reset()
}

/// Persists the chosen screenshot folder as a security-scoped bookmark so access survives restarts
/// (required with App Sandbox; harmless without). Stale bookmarks are refreshed transparently.
final class BookmarkService: BookmarkServicing, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard, key: String = "output.folderBookmark") {
        self.defaults = defaults
        self.key = key
    }

    func select(folder: URL) throws {
        let data = try folder.bookmarkData(options: [.withSecurityScope],
                                           includingResourceValuesForKeys: nil, relativeTo: nil)
        lock.lock(); defer { lock.unlock() }
        defaults.set(data, forKey: key)
    }

    func selectedFolder() -> URL? {
        lock.lock(); defer { lock.unlock() }
        guard let data = defaults.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope],
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else {
            defaults.removeObject(forKey: key) // unusable bookmark: fall back to the default folder
            return nil
        }
        if stale {
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? url.bookmarkData(options: [.withSecurityScope],
                                                 includingResourceValuesForKeys: nil, relativeTo: nil) {
                defaults.set(fresh, forKey: key)
            }
        }
        return url
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        defaults.removeObject(forKey: key)
    }
}
