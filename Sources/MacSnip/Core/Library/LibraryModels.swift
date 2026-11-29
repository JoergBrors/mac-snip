import CoreGraphics
import Foundation

enum ImageSource: String, Codable, CaseIterable, Sendable {
    case capture, clipboard, camera, deviceImport, scanner
    var titleKey: String { "source.\(rawValue)" }
}

enum ContentCategory: String, Codable, CaseIterable, Sendable {
    case code, document, web, chat, email, table, design, settings, error, media, other
    var titleKey: String { "category.\(rawValue)" }
}

enum AnalysisEngine: String, Codable, Sendable {
    /// On-device language model that saw the image.
    case appleIntelligenceVision
    /// On-device language model working from the recognized text only.
    case appleIntelligenceText
    /// Text recognition and classification only.
    case vision
    var titleKey: String { "engine.\(rawValue)" }
}

struct Fact: Codable, Equatable, Hashable, Sendable {
    var label: String
    var value: String
}

/// Structured description of an image. Produced on device.
struct ImageAnalysis: Codable, Equatable, Sendable {
    var title: String
    var summary: String
    /// What the picture itself shows. Only from a model that saw the image.
    var visualDescription: String?
    var category: ContentCategory
    var tags: [String]
    var facts: [Fact]
    var text: String
    var links: [String]
    var emails: [String]
    var phoneNumbers: [String]
    var dates: [String]
    var visualLabels: [String]
    var barcodes: [String]
    var engine: AnalysisEngine
    var language: String
    var analyzedAt: Date
    var advanced: AdvancedAnalysis? = nil
}

struct ArchivedImage: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var date: Date
    var source: ImageSource
    var mode: CaptureMode?
    var width: Int
    var height: Int
    /// Files inside the library folder.
    var imageFile: String
    var thumbnailFile: String
    /// Bytes used by image and thumbnail.
    var byteSize: Int64
    /// SHA-256 of the pixels, to store identical images only once.
    var contentHash: String
    /// Copy the user saved elsewhere. The library never deletes it.
    var savedPath: String?
    var analysis: ImageAnalysis?

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        var fields: [String] = [savedPath ?? ""]
        if let a = analysis {
            fields += [a.title, a.summary, a.visualDescription ?? "", a.text] + a.tags + (a.advanced?.searchTerms ?? []) + a.links + a.emails + a.barcodes
            fields += a.facts.flatMap { [$0.label, $0.value] }
        }
        return fields.contains { $0.localizedStandardContains(q) }
    }
}

/// A CGImage is immutable; this lets it cross concurrency domains.
struct ImageBox: @unchecked Sendable {
    let image: CGImage
    /// Metadata of the file the image came from, read before any re-encoding.
    var metadata: FileMetadata? = nil
}

struct LibraryLimits: Equatable, Sendable {
    var maxItems: Int
    var maxBytes: Int64
    var retentionDays: Int
}

enum LibraryQuota {
    /// The library may never use more than this share of the disk's capacity.
    static let maximumDiskShare = 0.05

    static func ceiling(diskCapacity: Int64) -> Int64 {
        Int64(Double(max(diskCapacity, 0)) * maximumDiskShare)
    }

    /// The user's limit, capped at 5 % of the disk.
    static func effectiveBytes(requestedMegabytes: Int, diskCapacity: Int64) -> Int64 {
        min(Int64(max(requestedMegabytes, 0)) * 1_000_000, ceiling(diskCapacity: diskCapacity))
    }
}

/// Pure eviction policy: newest first; drops expired items and everything beyond the count or byte limit.
enum LibraryRetention {
    static func apply(_ items: [ArchivedImage], limits: LibraryLimits, now: Date = Date())
        -> (kept: [ArchivedImage], removed: [ArchivedImage]) {
        let cutoff = now.addingTimeInterval(-Double(limits.retentionDays) * 86_400)
        var kept: [ArchivedImage] = [], removed: [ArchivedImage] = []
        var bytes: Int64 = 0
        var full = false
        for item in items.sorted(by: { $0.date > $1.date }) {
            if !full, item.date >= cutoff, kept.count < limits.maxItems, bytes + item.byteSize <= limits.maxBytes {
                kept.append(item)
                bytes += item.byteSize
            } else {
                // Once a limit is hit, older items go too (no gaps in the timeline).
                if item.date >= cutoff { full = true }
                removed.append(item)
            }
        }
        return (kept, removed)
    }
}
