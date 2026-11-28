import Foundation

struct ExportOutcome {
    var savedURL: URL?
    var clipboardCopied = false
    var clipboardError: Error?
    var saveError: Error?
    var attemptedClipboard = false
    var attemptedSave = false

    /// Succeeded if every attempted sink worked, "partial" if only some did.
    var status: CaptureStatus {
        let ok = (clipboardCopied ? 1 : 0) + (savedURL != nil ? 1 : 0)
        let wanted = (attemptedClipboard ? 1 : 0) + (attemptedSave ? 1 : 0)
        if ok == 0 { return .failed }
        return ok == wanted ? .success : .partial
    }
}

/// Clipboard and file output are independent: a failure in one never prevents the other.
@MainActor
final class ScreenshotExporter {
    private let clipboard: ClipboardServicing
    private let storage: FileStoring
    private let encoder: ImageEncoding

    init(clipboard: ClipboardServicing, storage: FileStoring, encoder: ImageEncoding) {
        self.clipboard = clipboard
        self.storage = storage
        self.encoder = encoder
    }

    func export(_ shot: CapturedImage, settings: AppSettings, directory: URL, sequence: Int) async -> ExportOutcome {
        var outcome = ExportOutcome()
        let image = shot.image

        // 1. File output
        if settings.autoSave {
            outcome.attemptedSave = true
            do {
                let encoder = self.encoder
                // Fall back to PNG (including the file extension) if the format cannot be encoded here.
                let format = encoder.supports(settings.format) ? settings.format : .png
                let quality = settings.jpegQuality
                let data = try await Task.detached { try encoder.encode(image, format: format, jpegQuality: quality) }.value
                let request = SaveRequest(
                    directory: directory, structure: settings.directoryStructure, template: settings.filenameTemplate,
                    format: format,
                    context: FilenameContext(date: shot.date, sequence: sequence, mode: shot.mode,
                                             displayID: shot.displayID, width: shot.width, height: shot.height))
                outcome.savedURL = try await storage.save(data: data, request: request)
            } catch {
                outcome.saveError = error
            }
        }

        // 2. Clipboard output (independent of the result above, except for path/file-URL modes)
        if settings.copyToClipboard {
            outcome.attemptedClipboard = true
            do {
                switch (settings.clipboardMode, outcome.savedURL) {
                case (.filePath, let url?): try clipboard.copyFilePath(url); outcome.clipboardCopied = true
                case (.fileURL, let url?): try clipboard.copyFileURL(url); outcome.clipboardCopied = true
                default: // image mode, or path mode without a saved file: fall back to the image itself
                    let encoder = self.encoder
                    let (png, tiff) = try await Task.detached {
                        (try encoder.encode(image, format: .png, jpegQuality: 1),
                         try encoder.encode(image, format: .tiff, jpegQuality: 1))
                    }.value
                    try clipboard.copyImage(png: png, tiff: tiff)
                    outcome.clipboardCopied = true
                }
            } catch {
                outcome.clipboardError = error
            }
        }
        return outcome
    }
}
