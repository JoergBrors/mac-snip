import Foundation
import os

/// Runtime localization with an optional in-app language override (en / de).
enum L10n {
    private static let override = OSAllocatedUnfairLock<String?>(initialState: nil)

    /// `nil` follows the macOS system language.
    static func setLanguage(_ language: AppLanguage) {
        override.withLock { $0 = (language == .system) ? nil : language.rawValue }
    }

    static func bundle(for code: String?) -> Bundle {
        if let code, let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let b = Bundle(path: path) { return b }
        return .main
    }

    static func t(_ key: String, _ args: CVarArg...) -> String {
        let code = override.withLock { $0 }
        let format = bundle(for: code).localizedString(forKey: key, value: key, table: nil)
        return args.isEmpty ? format : String(format: format, locale: Locale.current, arguments: args)
    }

    static func t(_ key: String, in code: String, _ args: CVarArg...) -> String {
        let format = bundle(for: code).localizedString(forKey: key, value: key, table: nil)
        return args.isEmpty ? format : String(format: format, arguments: args)
    }
}

extension CaptureError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .permissionDenied: L10n.t("error.permissionDenied")
        case .invalidSelection: L10n.t("error.invalidSelection")
        case .selectionOutsideDisplays: L10n.t("error.outsideDisplays")
        case .displayUnavailable: L10n.t("error.displayUnavailable")
        case .windowUnavailable: L10n.t("error.windowUnavailable")
        case .displayConfigurationChanged: L10n.t("error.displayChanged")
        case .protectedContent: L10n.t("error.protectedContent")
        case .noLastCapture: L10n.t("error.noLastCapture")
        case .lastCaptureInvalid: L10n.t("error.lastCaptureInvalid")
        case .busy: L10n.t("error.busy")
        case .captureFailed(let m): L10n.t("error.captureFailed", m)
        }
    }
}

extension StorageError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .folderUnavailable(let p): L10n.t("error.folderUnavailable", p)
        case .diskFull: L10n.t("error.diskFull")
        case .noWritePermission(let p): L10n.t("error.noWritePermission", p)
        case .encodingFailed: L10n.t("error.encodingFailed")
        case .writeFailed(let m): L10n.t("error.writeFailed", m)
        }
    }
}

extension ClipboardError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .writeFailed: L10n.t("error.clipboardFailed")
        case .noSavedFile: L10n.t("error.clipboardNoFile")
        }
    }
}

extension HotkeyError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidShortcut: L10n.t("error.hotkeyInvalid")
        case .conflict: L10n.t("error.hotkeyConflict")
        case .failed(let s): L10n.t("error.hotkeyFailed", Int(s))
        }
    }
}
