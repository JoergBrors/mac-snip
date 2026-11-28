import Foundation

// Value types without UI dependencies.

enum CaptureMode: String, Codable, CaseIterable, Sendable {
    case region, window, screen, allScreens, repeatLast
    /// A picture from a camera or imported from a device; not a screen capture mode.
    case camera

    static let screenModes: [CaptureMode] = [.region, .window, .screen, .allScreens, .repeatLast]

    var titleKey: String { "mode.\(rawValue)" }
}

enum DelayTiming: String, Codable, CaseIterable, Sendable {
    case afterSelection, beforeSelection
    var titleKey: String { "delayTiming.\(rawValue)" }
}

enum ImageFormat: String, Codable, CaseIterable, Sendable {
    case png, jpeg, tiff, heic

    var fileExtension: String { self == .jpeg ? "jpg" : rawValue }
    var utiIdentifier: String {
        switch self {
        case .png: "public.png"
        case .jpeg: "public.jpeg"
        case .tiff: "public.tiff"
        case .heic: "public.heic"
        }
    }
    var title: String { rawValue.uppercased() }
}

enum DirectoryStructure: String, Codable, CaseIterable, Sendable {
    case single, yearMonth, yearMonthDay
    var titleKey: String { "dirStructure.\(rawValue)" }
}

enum ClipboardMode: String, Codable, CaseIterable, Sendable {
    case image, filePath, fileURL
    var titleKey: String { "clipboardMode.\(rawValue)" }
}

enum AppearanceMode: String, Codable, CaseIterable, Sendable {
    case system, light, dark
    var titleKey: String { "appearance.\(rawValue)" }
}

enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system, en, de
    var titleKey: String { "language.\(rawValue)" }
}

enum CaptureStatus: String, Codable, Sendable {
    case success, partial, failed
}

/// Capture delay presets and limits.
enum CaptureDelay {
    static let presets: [Int] = [0, 3, 5, 10, 15, 30]
    static let range: ClosedRange<Int> = 0...60
    static func clamp(_ seconds: Int) -> Int { min(max(seconds, range.lowerBound), range.upperBound) }
    static func isPreset(_ seconds: Int) -> Bool { presets.contains(seconds) }
}

/// Errors of the capture pipeline. Localized descriptions live in `CaptureError+Localized.swift`.
enum CaptureError: Error, Equatable, Sendable {
    case permissionDenied
    case invalidSelection
    case selectionOutsideDisplays
    case displayUnavailable
    case windowUnavailable
    case displayConfigurationChanged
    case protectedContent
    case noLastCapture
    case lastCaptureInvalid
    case busy
    case captureFailed(String)
}

enum StorageError: Error, Equatable, Sendable {
    case folderUnavailable(String)
    case diskFull
    case noWritePermission(String)
    case encodingFailed
    case writeFailed(String)
}

enum ClipboardError: Error, Equatable, Sendable {
    case writeFailed
    case noSavedFile
}
