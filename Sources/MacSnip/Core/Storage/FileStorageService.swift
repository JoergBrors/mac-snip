import Foundation

struct SaveRequest: Sendable {
    var directory: URL
    var structure: DirectoryStructure
    var template: String
    var format: ImageFormat
    var context: FilenameContext
}

protocol FileStoring: Sendable {
    func save(data: Data, request: SaveRequest) async throws -> URL
}

enum StoragePaths {
    static var defaultDirectory: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacSnip", isDirectory: true)
    }
}

struct FileStorageService: FileStoring {
    func save(data: Data, request: SaveRequest) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try Self.saveSync(data: data, request: request)
        }.value
    }

    static func saveSync(data: Data, request: SaveRequest, fileManager fm: FileManager = .default) throws -> URL {
        let root = request.directory
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }

        // A vanished external volume must not be "recreated" under /Volumes.
        let comps = root.standardizedFileURL.pathComponents
        if comps.count > 2, comps[1] == "Volumes" {
            let volume = "/Volumes/" + comps[2]
            if !fm.fileExists(atPath: volume) { throw StorageError.folderUnavailable(root.path) }
        }

        var dir = root
        for c in FilenameGenerator.subdirectoryComponents(structure: request.structure, date: request.context.date) {
            dir.appendPathComponent(c, isDirectory: true)
        }
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            throw map(error, path: dir.path)
        }

        let base = FilenameGenerator.makeBaseName(template: request.template, context: request.context)
        for attempt in 0..<10_000 {
            let url = dir.appendingPathComponent(
                FilenameGenerator.fileName(base: base, ext: request.format.fileExtension, attempt: attempt))
            do {
                // .withoutOverwriting is atomic with respect to existing files, so no race between check and write.
                try data.write(to: url, options: [.withoutOverwriting])
                return url
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            } catch {
                throw map(error, path: dir.path)
            }
        }
        throw StorageError.writeFailed("too many name collisions")
    }

    static func map(_ error: Error, path: String) -> StorageError {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain {
            switch CocoaError.Code(rawValue: ns.code) {
            case .fileWriteOutOfSpace: return .diskFull
            case .fileWriteNoPermission: return .noWritePermission(path)
            case .fileNoSuchFile, .fileWriteVolumeReadOnly, .fileWriteInvalidFileName, .fileReadNoSuchFile:
                return .folderUnavailable(path)
            default: break
            }
        }
        if ns.domain == NSPOSIXErrorDomain {
            switch Int32(ns.code) {
            case ENOSPC: return .diskFull
            case EACCES, EPERM, EROFS: return .noWritePermission(path)
            case ENOENT, ENODEV: return .folderUnavailable(path)
            default: break
            }
        }
        return .writeFailed(ns.localizedDescription)
    }
}
