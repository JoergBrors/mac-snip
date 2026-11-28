import Foundation

/// Content of the JSON file that accompanies one saved image.
struct SavedImageMetadata: Codable, Equatable, Sendable {
    /// 2: `analysis.advanced` added; 3: rotation, barcodes, inventory and products. All additions are optional,
    /// so older files remain readable.
    var schemaVersion = 3
    var generator = "MacSnip"
    var file: String
    var capturedAt: Date
    var source: ImageSource
    var mode: CaptureMode?
    var width: Int
    var height: Int
    var format: String
    var byteSize: Int64
    var analysis: ImageAnalysis?
}

protocol MetadataWriting: Sendable {
    /// Writes the JSON file of `metadata.file` into the folder.
    func write(_ metadata: SavedImageMetadata, in folder: URL) async throws
}

/// One JSON file per image: `<image file name>.metadaten.json`. Writes are serialized and atomic.
actor MetadataFileWriter: MetadataWriting {
    static let suffix = ".metadaten.json"

    static func url(forImage file: String, in folder: URL) -> URL {
        folder.appendingPathComponent(file + suffix)
    }

    func write(_ metadata: SavedImageMetadata, in folder: URL) throws {
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        let url = Self.url(forImage: metadata.file, in: folder)
        if FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url) // unreadable (e.g. not yet synced): fail, do not overwrite
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if (try? decoder.decode(SavedImageMetadata.self, from: data))?.generator != "MacSnip" {
                // Someone else's or a damaged file: preserve it under another name.
                let stamp = Int(Date().timeIntervalSince1970 * 1000)
                try FileManager.default.moveItem(
                    at: url, to: folder.appendingPathComponent("\(metadata.file).alt-\(stamp).json"))
            }
        }
        try Self.encode(metadata).write(to: url, options: .atomic)
    }

    static func encode(_ metadata: SavedImageMetadata) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(metadata)
    }
}
