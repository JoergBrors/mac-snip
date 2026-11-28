import Foundation
import NaturalLanguage

/// Ranked search over the image history: every word of the query must be found, either literally or - for titles
/// and keywords - as a word with a similar meaning. Runs entirely on the device.
enum SmartSearch {
    /// 0 (unrelated) ... 1 (same meaning), or nil when unknown.
    typealias Similarity = (String, String) -> Double?

    static let minimumSimilarity = 0.55

    private static let stopWords: Set<String> = [
        "der", "die", "das", "ein", "eine", "einer", "von", "vom", "mit", "und", "oder", "in", "im", "auf", "zu", "zum",
        "zur", "fur", "bild", "bilder", "screenshot", "zeige", "suche", "finde",
        "the", "a", "an", "of", "with", "and", "or", "on", "to", "for", "image", "images", "picture", "show", "find",
    ]

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    static func words(_ text: String) -> [String] {
        normalize(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    static func rank(_ items: [ArchivedImage], query: String, now: Date = Date(), calendar: Calendar = .current,
                     similarity: Similarity = SmartSearch.wordSimilarity) -> [ArchivedImage] {
        var terms = words(query).filter { !stopWords.contains($0) }
        var pool = items
        // "today" and "yesterday" restrict by date instead of searching for the word.
        for (names, offset) in [(["heute", "today"], 0), (["gestern", "yesterday"], -1)] {
            guard terms.contains(where: names.contains) else { continue }
            terms.removeAll(where: names.contains)
            if let day = calendar.date(byAdding: .day, value: offset, to: now) {
                pool = pool.filter { calendar.isDate($0.date, inSameDayAs: day) }
            }
        }
        let newestFirst = pool.sorted { $0.date > $1.date }
        guard !terms.isEmpty else { return newestFirst }
        let scored: [(ArchivedImage, Double)] = newestFirst.compactMap { item in
            let fields = weightedFields(item)
            var total = 0.0
            for term in terms {
                var best = fields.filter { $0.text.contains(term) }.map(\.weight).max() ?? 0
                if best == 0, term.count >= 3 {
                    for field in fields where field.semantic {
                        for word in words(field.text) {
                            if let s = similarity(term, word), s >= minimumSimilarity {
                                best = max(best, field.weight * s * 0.5)
                            }
                        }
                    }
                }
                if best == 0 { return nil }
                total += best
            }
            return (item, total)
        }
        // Stable sort: equal scores stay newest first.
        return scored.enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map(\.element.0)
    }

    private static func weightedFields(_ item: ArchivedImage) -> [(text: String, weight: Double, semantic: Bool)] {
        var fields: [(String, Double, Bool)] = [(item.savedPath ?? "", 1, false)]
        if let a = item.analysis {
            fields += [
                (a.title, 5, true), (a.tags.joined(separator: " "), 4, true),
                (L10n.t(a.category.titleKey) + " " + a.category.rawValue, 3, true),
                (a.facts.map { "\($0.label) \($0.value)" }.joined(separator: " "), 3, false),
                (a.summary, 2, false), (a.visualDescription ?? "", 2, false), (a.text, 1, false),
                ((a.links + a.emails + a.phoneNumbers + a.barcodes).joined(separator: " "), 1, false),
            ]
            if let x = a.advanced {
                let named = x.interpretation.map { ($0.landmarks + $0.logos + $0.locations).map(\.name) } ?? []
                let hardware = (x.inventory ?? []).map { "\($0.value) \($0.unit ?? "")" } + (x.barcodes ?? []).map(\.payload)
                    + (x.interpretation?.products ?? []).map(\.name)
                fields.append((hardware.joined(separator: " "), 4, false))
                fields += [
                    ((named + x.locations.map(\.place)).joined(separator: " "), 3, false),
                    ((x.objects.map(\.label) + x.scene.map(\.label)).joined(separator: " "), 2, true),
                    (x.searchTerms.joined(separator: " "), 1, false),
                ]
            }
        }
        return fields.map { (normalize($0.0), $0.1, $0.2) }
    }

    /// Apple's word embeddings (German and English); nil where unavailable or a word is unknown.
    static func wordSimilarity(_ a: String, _ b: String) -> Double? {
        for language in [NLLanguage.german, .english] {
            guard let embedding = NLEmbedding.wordEmbedding(for: language), embedding.contains(a),
                  embedding.contains(b) else { continue }
            return max(0, 1 - embedding.distance(between: a, and: b) / 2)
        }
        return nil
    }
}
