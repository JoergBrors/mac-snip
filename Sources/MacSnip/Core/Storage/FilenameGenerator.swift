import Foundation

struct FilenameContext: Sendable, Equatable {
    var date: Date
    var sequence: Int
    var mode: CaptureMode
    var displayID: UInt32
    var width: Int
    var height: Int
}

enum FilenameGenerator {
    /// Tokens: {date} {time} {millis} {seq} {mode} {display} {width} {height}
    static let tokens = ["{date}", "{time}", "{millis}", "{seq}", "{mode}", "{display}", "{width}", "{height}"]

    static func makeBaseName(template: String, context: FilenameContext, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        func fmt(_ pattern: String) -> String { f.dateFormat = pattern; return f.string(from: context.date) }

        var name = template
        let values: [(String, String)] = [
            ("{date}", fmt("yyyy-MM-dd")),
            ("{time}", fmt("HH-mm-ss")),
            ("{millis}", fmt("SSS")),
            ("{seq}", String(format: "%04d", context.sequence)),
            ("{mode}", context.mode.rawValue),
            ("{display}", String(context.displayID)),
            ("{width}", String(context.width)),
            ("{height}", String(context.height)),
        ]
        for (token, value) in values { name = name.replacingOccurrences(of: token, with: value) }
        return sanitize(name)
    }

    /// Removes path separators and control characters; never returns an empty or dot-only name.
    static func sanitize(_ name: String) -> String {
        var s = name.unicodeScalars.map { scalar -> Character in
            if scalar == "/" || scalar == ":" || scalar.value < 32 { return "_" }
            return Character(scalar)
        }.map(String.init).joined()
        s = s.trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst() }
        if s.count > 200 { s = String(s.prefix(200)) }
        return s.isEmpty ? "MacSnip" : s
    }

    static func subdirectoryComponents(structure: DirectoryStructure, date: Date,
                                       timeZone: TimeZone = .current) -> [String] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        func fmt(_ p: String) -> String { f.dateFormat = p; return f.string(from: date) }
        switch structure {
        case .single: return []
        case .yearMonth: return [fmt("yyyy"), fmt("MM")]
        case .yearMonthDay: return [fmt("yyyy"), fmt("MM"), fmt("dd")]
        }
    }

    /// Candidate file name for the n-th collision attempt (0 = no suffix).
    static func fileName(base: String, ext: String, attempt: Int) -> String {
        attempt == 0 ? "\(base).\(ext)" : "\(base)_\(attempt).\(ext)"
    }
}
