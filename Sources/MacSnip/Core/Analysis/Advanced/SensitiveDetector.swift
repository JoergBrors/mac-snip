import Foundation

/// Pattern-based search for sensitive text. It finds typical formats only: it can miss things and raise false
/// alarms, so every result is "possible".
enum SensitiveDetector {
    struct Match: Equatable {
        var kind: SensitiveKind
        var value: String
    }

    static func matches(in line: String) -> [Match] {
        var found: [Match] = []
        func add(_ kind: SensitiveKind, _ pattern: String, options: NSRegularExpression.Options = [],
                 accept: (String) -> Bool = { _ in true }) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return }
            for match in regex.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                guard let range = Range(match.range, in: line) else { continue }
                let value = String(line[range]).trimmingCharacters(in: .whitespaces)
                if accept(value) { found.append(Match(kind: kind, value: value)) }
            }
        }
        add(.email, #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, options: .caseInsensitive)
        add(.iban, #"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?\b"#, accept: isValidIBAN)
        add(.creditCard, #"\b(?:\d[ -]?){12,18}\d\b"#, accept: passesLuhn)
        add(.secret, #"(?i)\b(?:password|passwort|kennwort|pwd|api[_ -]?key|secret|token|pin)\b\s*[:=]\s*\S{3,}"#)
        add(.secret, #"\b(?:sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16})\b"#)
        // German-style plates ("M-AB 1234", "HH AB 123E"); other countries are not covered.
        add(.licensePlate, #"\b[A-ZÄÖÜ]{1,3}[- ][A-Z]{1,2} ?[1-9]\d{0,3}[EH]?\b"#)
        if !found.contains(where: { $0.kind == .iban || $0.kind == .creditCard }),
           let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue) {
            for match in detector.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                if let range = Range(match.range, in: line) {
                    found.append(Match(kind: .phone, value: String(line[range])))
                }
            }
        }
        return found
    }

    static func findings(in lines: [TextLine]) -> [SensitiveFinding] {
        lines.flatMap { line in
            matches(in: line.text).map {
                // The whole line is the position: partial boxes could leave characters visible.
                SensitiveFinding(kind: $0.kind, masked: mask($0.value), box: line.box)
            }
        }
    }

    /// Keeps at most the first and last two characters.
    static func mask(_ value: String) -> String {
        guard value.count > 6 else { return String(repeating: "•", count: value.count) }
        return value.prefix(2) + String(repeating: "•", count: min(value.count - 4, 12)) + value.suffix(2)
    }

    static func isValidIBAN(_ candidate: String) -> Bool {
        let compact = candidate.filter { !$0.isWhitespace }
        guard (15...34).contains(compact.count) else { return false }
        var remainder = 0
        for character in compact.dropFirst(4) + compact.prefix(4) {
            guard let value = Int(String(character), radix: 36) else { return false }
            remainder = (remainder * (value > 9 ? 100 : 10) + value) % 97
        }
        return remainder == 1
    }

    static func passesLuhn(_ candidate: String) -> Bool {
        let digits = candidate.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count), Set(digits).count > 1 else { return false }
        let sum = digits.reversed().enumerated().reduce(0) { total, pair in
            let doubled = pair.offset % 2 == 1 ? pair.element * 2 : pair.element
            return total + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum % 10 == 0
    }
}
