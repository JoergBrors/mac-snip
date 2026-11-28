import CoreGraphics
import CryptoKit
import Foundation
import ImageIO

protocol ImageLibraryStoring: Sendable {
    func all() async -> [ArchivedImage]
    func add(_ image: ImageBox, source: ImageSource, mode: CaptureMode?, savedPath: String?,
             date: Date, limits: LibraryLimits) async -> ArchivedImage?
    func setAnalysis(_ analysis: ImageAnalysis, for id: UUID) async
    func remove(id: UUID) async
    func clear() async
    func enforce(_ limits: LibraryLimits) async
    func imageURL(for item: ArchivedImage) async -> URL
    func thumbnailURL(for item: ArchivedImage) async -> URL
    func diskCapacity() async -> Int64
}

/// Space-saving local image store: HEIC images, small JPEG thumbnails and one JSON index.
actor ImageLibrary: ImageLibraryStoring {
    static let didChange = Notification.Name("MacSnip.libraryDidChange")
    static let maximumEdge = 5120
    static let thumbnailEdge = 320

    static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MacSnip/Library", isDirectory: true)
    }

    private let root: URL
    private let capacityOverride: Int64?
    private var cache: [ArchivedImage]?

    init(root: URL = ImageLibrary.defaultRoot, diskCapacity: Int64? = nil) {
        self.root = root
        capacityOverride = diskCapacity
    }

    private var indexURL: URL { root.appendingPathComponent("index.json") }
    func imageURL(for item: ArchivedImage) -> URL { root.appendingPathComponent(item.imageFile) }
    func thumbnailURL(for item: ArchivedImage) -> URL { root.appendingPathComponent(item.thumbnailFile) }
    func all() -> [ArchivedImage] { load().sorted { $0.date > $1.date } }

    func diskCapacity() -> Int64 {
        if let capacityOverride { return capacityOverride }
        var url = root
        while !FileManager.default.fileExists(atPath: url.path), url.pathComponents.count > 1 {
            url.deleteLastPathComponent()
        }
        let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey])
        return Int64(values?.volumeTotalCapacity ?? 0)
    }

    /// Stores the image. An identical image is only moved to the top. Returns nil when it cannot be stored
    /// within the limits.
    func add(_ image: ImageBox, source: ImageSource, mode: CaptureMode?, savedPath: String?,
             date: Date, limits: LibraryLimits) -> ArchivedImage? {
        let hash = Self.pixelHash(image.image)
        var items = load()
        if let index = items.firstIndex(where: { $0.contentHash == hash }) {
            items[index].date = date
            if let savedPath { items[index].savedPath = savedPath }
            let item = items[index]
            commit(items, limits: limits)
            return load().contains { $0.id == item.id } ? item : nil
        }
        do {
            try prepareFolder()
            let id = UUID()
            let scaled = Self.scaled(image.image, maximumEdge: Self.maximumEdge)
            let (data, ext) = try Self.compress(scaled)
            let thumbnail = try Self.encode(Self.scaled(scaled, maximumEdge: Self.thumbnailEdge),
                                            type: "public.jpeg", quality: 0.7)
            let size = Int64(data.count + thumbnail.count)
            guard size <= limits.maxBytes, limits.maxItems > 0 else { return nil }
            let item = ArchivedImage(
                id: id, date: date, source: source, mode: mode, width: scaled.width, height: scaled.height,
                imageFile: "\(id.uuidString).\(ext)", thumbnailFile: "\(id.uuidString).thumb.jpg",
                byteSize: size, contentHash: hash, savedPath: savedPath, analysis: nil)
            try data.write(to: imageURL(for: item), options: .atomic)
            try thumbnail.write(to: thumbnailURL(for: item), options: .atomic)
            items.append(item)
            commit(items, limits: limits)
            return load().contains { $0.id == id } ? item : nil
        } catch {
            LoggingService.shared.error("Library write failed")
            return nil
        }
    }

    func setAnalysis(_ analysis: ImageAnalysis, for id: UUID) {
        var items = load()
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].analysis = analysis
        store(items)
    }

    func remove(id: UUID) {
        var items = load()
        let removed = items.filter { $0.id == id }
        items.removeAll { $0.id == id }
        removed.forEach(deleteFiles)
        store(items)
    }

    /// Removes the library's own copies only; files the user saved are never touched.
    func clear() {
        load().forEach(deleteFiles)
        store([])
    }

    func enforce(_ limits: LibraryLimits) {
        // A byte limit of 0 means the disk size could not be determined: never delete on that basis.
        let items = load()
        guard limits.maxBytes > 0, !LibraryRetention.apply(items, limits: limits).removed.isEmpty else { return }
        commit(items, limits: limits)
    }

    // MARK: Persistence

    private func commit(_ items: [ArchivedImage], limits: LibraryLimits) {
        let result = LibraryRetention.apply(items, limits: limits)
        result.removed.forEach(deleteFiles)
        store(result.kept)
    }

    private func deleteFiles(_ item: ArchivedImage) {
        try? FileManager.default.removeItem(at: imageURL(for: item))
        try? FileManager.default.removeItem(at: thumbnailURL(for: item))
    }

    private func prepareFolder() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        var url = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true // a temporary area, not worth backup space
        try? url.setResourceValues(values)
    }

    private func load() -> [ArchivedImage] {
        if let cache { return cache }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var items: [ArchivedImage] = []
        if let data = try? Data(contentsOf: indexURL) {
            if let decoded = try? decoder.decode([ArchivedImage].self, from: data) {
                items = decoded
            } else { // keep the unreadable index for inspection instead of overwriting it
                try? FileManager.default.moveItem(at: indexURL, to: root.appendingPathComponent(
                    "index.corrupt-\(Int(Date().timeIntervalSince1970)).json"))
            }
        }
        cache = items
        return items
    }

    private func store(_ items: [ArchivedImage]) {
        cache = items
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            try prepareFolder()
            try encoder.encode(items).write(to: indexURL, options: .atomic)
        } catch {
            LoggingService.shared.error("Library index write failed")
        }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    // MARK: Image processing

    static func pixelHash(_ image: CGImage) -> String {
        var hasher = SHA256()
        var header = [Int32(image.width), Int32(image.height)]
        header.withUnsafeMutableBytes { hasher.update(bufferPointer: UnsafeRawBufferPointer($0)) }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            hasher.update(bufferPointer: UnsafeRawBufferPointer(buffer))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func scaled(_ image: CGImage, maximumEdge: Int) -> CGImage {
        let edge = max(image.width, image.height)
        guard edge > maximumEdge else { return image }
        let factor = Double(maximumEdge) / Double(edge)
        let w = max(Int(Double(image.width) * factor), 1), h = max(Int(Double(image.height) * factor), 1)
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage() ?? image
    }

    /// HEIC where available (much smaller than PNG for screenshots), JPEG otherwise.
    static func compress(_ image: CGImage) throws -> (Data, String) {
        if let data = try? encode(image, type: "public.heic", quality: 0.8) { return (data, "heic") }
        return (try encode(image, type: "public.jpeg", quality: 0.85), "jpg")
    }

    static func encode(_ image: CGImage, type: String, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else {
            throw StorageError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw StorageError.encodingFailed }
        return data as Data
    }
}
