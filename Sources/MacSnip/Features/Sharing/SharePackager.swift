import CoreGraphics
import Foundation
import ImageIO

/// What leaves the Mac when an image is shared. `imageOnly` is the default.
enum ShareContent: String, CaseIterable, Sendable {
    case imageOnly, withDescription, withText, embeddedMetadata, package
    var titleKey: String { "share.\(rawValue)" }
    var needsAnalysis: Bool { self != .imageOnly }
}

/// Builds the text and files of a share. Never modifies a file the user saved.
enum SharePackager {
    /// Title, summary, picture description, facts and links.
    static func descriptionText(_ a: ImageAnalysis) -> String {
        var blocks = [a.title, a.summary, a.visualDescription ?? ""]
        if !a.facts.isEmpty {
            blocks.append(([L10n.t("browser.facts", in: a.language) + ":"]
                + a.facts.map { "• \($0.label): \($0.value)" }).joined(separator: "\n"))
        }
        if !a.links.isEmpty { blocks.append(a.links.joined(separator: "\n")) }
        // Model guesses are marked as such wherever the text goes. Locations, sensitive findings and file
        // metadata are never part of it.
        if let i = a.advanced?.interpretation {
            let guesses = (i.landmarks + i.logos + (i.products ?? [])).map(\.name)
            if !guesses.isEmpty {
                blocks.append(L10n.t("provenance.assumption", in: a.language) + ": " + guesses.joined(separator: ", "))
            }
        }
        return blocks.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// The analysis as it may leave the Mac: without location hints and the original file's metadata (GPS).
    static func shareable(_ analysis: ImageAnalysis) -> ImageAnalysis {
        var result = analysis
        result.advanced?.fileMetadata = nil
        result.advanced?.locations = []
        result.advanced?.interpretation?.locations = []
        // Device identifiers and code contents stay on the Mac; inventory export is the way to pass them on.
        result.advanced?.inventory?.removeAll { $0.kind.isIdentifier }
        result.advanced?.barcodes?.removeAll { $0.content != .gtin }
        return result
    }

    static func recognizedText(_ a: ImageAnalysis) -> String { a.text }

    /// PNG with title, description and keywords in the standard IPTC/XMP fields. The full recognized text is
    /// deliberately not embedded, because it would travel unnoticed inside the picture.
    static func pngWithMetadata(_ image: CGImage, analysis a: ImageAnalysis) throws -> Data {
        let metadata = CGImageMetadataCreateMutable()
        func set(_ key: CFString, _ value: CFTypeRef) {
            CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyIPTCDictionary, key, value)
        }
        set(kCGImagePropertyIPTCObjectName, a.title as CFString)
        set(kCGImagePropertyIPTCCaptionAbstract, descriptionText(a) as CFString)
        if !a.tags.isEmpty { set(kCGImagePropertyIPTCKeywords, a.tags as CFArray) }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            throw StorageError.encodingFailed
        }
        CGImageDestinationAddImageAndMetadata(destination, image, metadata, nil)
        guard CGImageDestinationFinalize(destination) else { throw StorageError.encodingFailed }
        return data as Data
    }

    /// ZIP archive with the image (including embedded metadata), a text file and the complete JSON.
    static func package(_ image: CGImage, analysis a: ImageAnalysis, date: Date = Date()) throws -> URL {
        let work = try ShareFiles.newDirectory()
        let name = ShareFiles.baseName(image, date: date)
        let folder = work.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = try pngWithMetadata(image, analysis: a)
        try png.write(to: folder.appendingPathComponent("\(name).png"))

        var text = descriptionText(a)
        if !a.text.isEmpty { text += "\n\n\(L10n.t("browser.text", in: a.language)):\n\(a.text)" }
        try Data(text.utf8).write(to: folder.appendingPathComponent("\(name).txt"))

        let metadata = SavedImageMetadata(file: "\(name).png", capturedAt: date, source: .capture, mode: nil,
                                          width: image.width, height: image.height, format: "png",
                                          byteSize: Int64(png.count), analysis: shareable(a))
        try MetadataFileWriter.encode(metadata).write(
            to: MetadataFileWriter.url(forImage: "\(name).png", in: folder))

        // Foundation creates a ZIP of a folder when it is read "for uploading"; the file only exists inside
        // the accessor, so it is copied out.
        let zip = work.appendingPathComponent("\(name).zip")
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinationError) {
            do { try FileManager.default.copyItem(at: $0, to: zip) } catch { copyError = error }
        }
        if let error = coordinationError ?? copyError { throw error }
        return zip
    }
}

/// Temporary files for opening, dragging and sharing; removed at the next start of MacSnip.
enum ShareFiles {
    static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("MacSnipShare", isDirectory: true)
    }

    static func newDirectory() throws -> URL {
        let directory = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        return directory
    }

    static func baseName(_ image: CGImage, date: Date) -> String {
        FilenameGenerator.makeBaseName(
            template: AppSettings.defaultFilenameTemplate,
            context: FilenameContext(date: date, sequence: 0, mode: .region, displayID: 0,
                                     width: image.width, height: image.height))
    }

    static func write(_ image: CGImage, encoder: ImageEncoding, date: Date = Date()) throws -> URL {
        try write(encoder.encode(image, format: .png, jpegQuality: 1), image: image, date: date)
    }

    static func write(_ png: Data, image: CGImage, date: Date = Date()) throws -> URL {
        let url = try newDirectory().appendingPathComponent("\(baseName(image, date: date)).png")
        try png.write(to: url, options: .atomic)
        return url
    }

    static func removeAll() { try? FileManager.default.removeItem(at: folder) }
}
