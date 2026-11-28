import CoreGraphics
import Foundation

/// Where a piece of information comes from. Shown with every result.
enum Provenance: String, Codable, CaseIterable, Sendable {
    /// Measured in the picture by Vision or found literally in its text.
    case observed
    /// Read from the file's metadata (EXIF, GPS, IPTC, XMP); it can be wrong or forged.
    case metadata
    /// Interpretation of a language model: unverified.
    case assumption
    var titleKey: String { "provenance.\(rawValue)" }
}

/// Analysis features that can be switched individually.
enum AnalysisFeature: String, Codable, CaseIterable, Sendable {
    case objects, scene, landmarks, logos, location, context, bilingual, metadata, privacy

    var titleKey: String { "feature.\(rawValue)" }
    /// Needs a language model that can see the image.
    var needsModel: Bool { [.landmarks, .logos, .location, .context, .bilingual].contains(self) }
    /// Location guesses and a second language are opt-in.
    static let defaults: Set<AnalysisFeature> = [.objects, .scene, .landmarks, .logos, .context, .metadata, .privacy]
}

/// Rectangle relative to the image (0...1), origin at the top left.
struct RelativeRect: Codable, Equatable, Hashable, Sendable {
    var x: Double, y: Double, width: Double, height: Double

    /// Vision uses a bottom-left origin.
    init(vision r: CGRect) {
        self.init(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }

    init(x: Double, y: Double, width: Double, height: Double) {
        func unit(_ v: Double) -> Double { v.isFinite ? min(max(v, 0), 1) : 0 }
        self.x = unit(x)
        self.y = unit(y)
        self.width = min(unit(width), 1 - self.x)
        self.height = min(unit(height), 1 - self.y)
    }
}

enum ObjectKind: String, Codable, Sendable {
    case object, animal, person, face
}

struct DetectedObject: Codable, Equatable, Hashable, Sendable {
    var kind: ObjectKind
    /// Classifier label; empty for people and faces (nobody is identified).
    var label: String
    var box: RelativeRect
    /// Vision's own confidence (0...1). Never invented; absent when Vision reports none.
    var confidence: Double?
}

struct SceneLabel: Codable, Equatable, Hashable, Sendable {
    var label: String
    var confidence: Double
}

enum SensitiveKind: String, Codable, CaseIterable, Sendable {
    case face, licensePlate, email, phone, iban, creditCard, secret
    var titleKey: String { "sensitive.\(rawValue)" }
}

/// A possibly sensitive spot. Only a masked excerpt is kept.
struct SensitiveFinding: Codable, Equatable, Hashable, Sendable {
    var kind: SensitiveKind
    var masked: String
    var box: RelativeRect?
}

/// A model's guess with the visual reason it gave.
struct Assumption: Codable, Equatable, Hashable, Sendable {
    var name: String
    var reason: String
}

struct LocationHint: Codable, Equatable, Hashable, Sendable {
    var place: String
    var basis: String
    var provenance: Provenance
}

/// Everything a language model concluded. Always an assumption.
struct Interpretation: Codable, Equatable, Sendable {
    var landmarks: [Assumption] = []
    var logos: [Assumption] = []
    var locations: [Assumption] = []
    var context: String = ""
    var symbolism: String = ""
    var descriptionDE: String?
    var descriptionEN: String?

    var isEmpty: Bool {
        landmarks.isEmpty && logos.isEmpty && locations.isEmpty && context.isEmpty && symbolism.isEmpty
            && (descriptionDE ?? "").isEmpty && (descriptionEN ?? "").isEmpty
    }
}

struct MetadataEntry: Codable, Equatable, Hashable, Sendable {
    var group: String
    var key: String
    var value: String
}

struct Coordinate: Codable, Equatable, Sendable {
    var latitude: Double
    var longitude: Double
}

struct FileMetadata: Codable, Equatable, Sendable {
    var entries: [MetadataEntry] = []
    var gps: Coordinate?
}

/// Optional extension of `ImageAnalysis`; older files and history entries simply do not have it.
struct AdvancedAnalysis: Codable, Equatable, Sendable {
    /// Features that were switched on when this was produced.
    var features: [AnalysisFeature]
    var objects: [DetectedObject] = []
    var scene: [SceneLabel] = []
    var sensitive: [SensitiveFinding] = []
    var locations: [LocationHint] = []
    var interpretation: Interpretation?
    var fileMetadata: FileMetadata?
    /// Requested features that could not run (no capable model on this Mac or it declined).
    var unavailable: [AnalysisFeature] = []

    var searchTerms: [String] {
        var terms = objects.map(\.label) + scene.map(\.label) + locations.map(\.place)
        if let i = interpretation {
            terms += (i.landmarks + i.logos + i.locations).map(\.name)
            terms += [i.context, i.symbolism, i.descriptionDE ?? "", i.descriptionEN ?? ""]
        }
        return terms.filter { !$0.isEmpty }
    }
}

/// Characteristics the history browser can filter by.
enum AnalysisTrait: String, CaseIterable, Sendable {
    case faces, sensitive, location, landmark, logo, objects
    var titleKey: String { "trait.\(rawValue)" }

    func applies(to a: AdvancedAnalysis?) -> Bool {
        guard let a else { return false }
        switch self {
        case .faces: return a.objects.contains { $0.kind == .face } || a.sensitive.contains { $0.kind == .face }
        case .sensitive: return !a.sensitive.isEmpty
        case .location: return !a.locations.isEmpty
        case .landmark: return !(a.interpretation?.landmarks.isEmpty ?? true)
        case .logo: return !(a.interpretation?.logos.isEmpty ?? true)
        case .objects: return !a.objects.isEmpty
        }
    }
}
