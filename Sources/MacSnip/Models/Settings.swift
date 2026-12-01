import Foundation

/// All persisted user settings. Never contains screenshot data.
struct AppSettings: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 4
    static let defaultFilenameTemplate = "MacSnip_{date}_{time}-{millis}"

    var schemaVersion = AppSettings.currentSchemaVersion

    // General
    var showPreview = true
    var playSound = true
    var showNotifications = false
    var showMenuBarCountdown = true
    var showFloatingCountdown = true
    var language: AppLanguage = .system
    var appearance: AppearanceMode = .system
    var hasCompletedOnboarding = false

    // Capture
    var shortcut = Shortcut.defaultShortcut // region capture
    /// Changed shortcuts of the other actions, keyed by `HotkeyAction`; missing = default.
    var extraShortcuts: [String: Shortcut] = [:]
    var disabledShortcuts: [String] = []
    var defaultMode: CaptureMode = .region
    var delaySeconds = 0
    var delayTiming: DelayTiming = .afterSelection
    var includeCursor = false
    var includeWindowShadow = true
    var overlayOpacity = 0.35
    var borderColorHex = "#0A84FF"
    var rememberLastRegion = true
    var cameraID: String?
    var cameraBatchMode = false
    var cameraName: String?
    var cameraAutoReconnect = true
    var cameraMenuStatus = true
    var cameraNotifications = false
    var cameraNotifyPhonesOnly = true
    var scannerID: String?
    var scanResolution = 300
    var scanMode = ""
    var scanSource = ""
    var scanPaperSize = PaperSize.automatic
    var scanDuplex = false
    var scanStraighten = false
    var scanRotate = true
    var scannerBackend = ""
    var scannerConfigLine = ""
    var scanNotifications = false
    /// Target language chosen for translating extracted text; empty follows the interface language.
    var translationLanguage = ""

    // Output
    var copyToClipboard = true
    var clipboardMode: ClipboardMode = .image
    var autoSave = false
    var saveDirectoryPath: String?
    var format: ImageFormat = .png
    var jpegQuality = 0.85
    var filenameTemplate = AppSettings.defaultFilenameTemplate
    var directoryStructure: DirectoryStructure = .single
    var sequenceCounter = 0

    // Preview
    var previewSeconds = 5.0

    // Image library (history). Nothing is retained unless the user enables it.
    var libraryEnabled = false
    var clipboardHistoryEnabled = false
    var analyzeContent = true
    /// Switched-on advanced analysis features (`AnalysisFeature` raw values).
    var analysisFeatures = AnalysisFeature.allCases.filter(AnalysisFeature.defaults.contains).map(\.rawValue)
    var libraryMaxItems = 200
    var libraryMaxMegabytes = 1000
    var historyRetentionDays = 30

    var enabledFeatures: Set<AnalysisFeature> { Set(analysisFeatures.compactMap(AnalysisFeature.init)) }

    /// Returns a copy with every value clamped into its valid range.
    func validated() -> AppSettings {
        var s = self
        s.delaySeconds = CaptureDelay.clamp(s.delaySeconds)
        s.overlayOpacity = min(max(s.overlayOpacity, 0.05), 0.85)
        s.jpegQuality = min(max(s.jpegQuality, 0.1), 1.0)
        s.previewSeconds = min(max(s.previewSeconds, 1), 30)
        s.libraryMaxItems = min(max(s.libraryMaxItems, 1), 5000)
        s.libraryMaxMegabytes = min(max(s.libraryMaxMegabytes, 50), 100_000)
        s.historyRetentionDays = min(max(s.historyRetentionDays, 1), 3650)
        s.sequenceCounter = max(s.sequenceCounter, 0)
        if !s.shortcut.isValid { s.shortcut = .defaultShortcut }
        if s.defaultMode == .camera { s.defaultMode = .region }
        s.extraShortcuts = s.extraShortcuts.filter { HotkeyAction(rawValue: $0.key) != nil && $0.value.isValid }
        if s.filenameTemplate.trimmingCharacters(in: .whitespaces).isEmpty {
            s.filenameTemplate = AppSettings.defaultFilenameTemplate
        }
        if RGBHex.parse(s.borderColorHex) == nil { s.borderColorHex = "#0A84FF" }
        s.schemaVersion = AppSettings.currentSchemaVersion
        return s
    }
}

enum RGBHex {
    static func parse(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    static func format(r: Double, g: Double, b: Double) -> String {
        func c(_ x: Double) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
}

/// Decodes stored settings tolerantly: unknown keys are ignored, missing keys take defaults,
/// keys with the wrong type are dropped individually, and values are clamped afterwards.
enum SettingsMigrator {
    private static let optionalKeys: Set<String> = ["saveDirectoryPath", "cameraID", "cameraName", "scannerID"]

    static func decode(_ data: Data) -> AppSettings {
        guard var stored = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return AppSettings()
        }
        let storedVersion = stored["schemaVersion"] as? Int ?? 0
        stored = migrate(stored, from: storedVersion)

        let defaults = (try? JSONEncoder().encode(AppSettings())).flatMap {
            (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any]
        } ?? [:]
        var merged = defaults
        // Optional properties are absent from the encoded defaults and must be listed explicitly.
        for (k, v) in stored where defaults[k] != nil || optionalKeys.contains(k) { merged[k] = v }

        for _ in 0..<(merged.count + 1) {
            guard let json = try? JSONSerialization.data(withJSONObject: merged) else { break }
            do {
                return try JSONDecoder().decode(AppSettings.self, from: json).validated()
            } catch let DecodingError.typeMismatch(_, ctx) where ctx.codingPath.first != nil {
                merged[ctx.codingPath[0].stringValue] = defaults[ctx.codingPath[0].stringValue]
            } catch let DecodingError.dataCorrupted(ctx) where ctx.codingPath.first != nil {
                merged[ctx.codingPath[0].stringValue] = defaults[ctx.codingPath[0].stringValue]
            } catch let DecodingError.keyNotFound(key, _) {
                merged[key.stringValue] = defaults[key.stringValue]
            } catch let DecodingError.valueNotFound(_, ctx) where ctx.codingPath.first != nil {
                merged[ctx.codingPath[0].stringValue] = defaults[ctx.codingPath[0].stringValue]
            } catch { break }
        }
        return AppSettings()
    }

    /// Step-wise migration hook. Version 0 (pre-release) used `delay` instead of `delaySeconds`.
    static func migrate(_ dict: [String: Any], from version: Int) -> [String: Any] {
        var d = dict
        if version < 1 {
            if let legacy = d["delay"] as? Int, d["delaySeconds"] == nil { d["delaySeconds"] = legacy }
            d.removeValue(forKey: "delay")
        }
        // Version 4 added features; a stored selection from before gets the new ones switched on.
        if version < 4, var features = d["analysisFeatures"] as? [String] {
            for new in ["orientation", "barcodes", "inventory", "product"] where !features.contains(new) {
                features.append(new)
            }
            d["analysisFeatures"] = features
        }
        // The default shortcut changed: Option+Q (up to version 1), Option+W (version 2), now Control+Option+W.
        // Only a stored former default of that version is replaced; shortcuts the user chose are kept.
        let formerDefaultKey: Int? = version < 2 ? 12 : (version == 2 ? 13 : nil)
        if let formerDefaultKey, let stored = d["shortcut"] as? [String: Any],
           stored["keyCode"] as? Int == formerDefaultKey, stored["modifiers"] as? Int == Int(Shortcut.option) {
            d["shortcut"] = ["keyCode": Int(Shortcut.defaultShortcut.keyCode),
                             "modifiers": Int(Shortcut.defaultShortcut.modifiers)]
        }
        return d
    }
}

/// Last capture region, persisted for "Repeat last capture".
struct LastCaptureRecord: Codable, Equatable, Sendable {
    var mode: CaptureMode
    /// Region in Quartz global coordinates (points, origin top-left of primary display).
    var x: Double, y: Double, width: Double, height: Double
    var displayID: UInt32
    var windowID: UInt32?

    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    init(mode: CaptureMode, rect: CGRect, displayID: UInt32, windowID: UInt32? = nil) {
        self.mode = mode
        x = rect.origin.x; y = rect.origin.y; width = rect.width; height = rect.height
        self.displayID = displayID
        self.windowID = windowID
    }
}
