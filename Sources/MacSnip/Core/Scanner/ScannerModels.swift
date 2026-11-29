import CoreGraphics
import Foundation

struct ScannerDevice: Identifiable, Equatable, Sendable {
    /// Unique across providers: "<provider>:<identifier>".
    var id: String
    var providerID: String
    /// The provider's own identifier.
    var localID: String
    var name: String
}

/// What one device reports. Empty lists mean "not selectable".
struct ScannerCapabilities: Equatable, Sendable {
    var resolutions: [Int] = []
    var modes: [String] = []
    var sources: [String] = []
    /// Largest scan area in millimetres, when reported.
    var maximumArea: CGSize?
    /// Sources can differ: a document feeder often takes longer sheets than the glass.
    var sourceAreas: [String: CGSize] = [:]
    var supportsDuplex = false

    func area(for source: String?) -> CGSize? { source.flatMap { sourceAreas[$0] } ?? maximumArea }
}

struct ScanSettings: Equatable, Sendable {
    var resolution: Int?
    var mode: String?
    var source: String?
    var paper = PaperSize.automatic
    var duplex = false

    /// Keeps wishes the device supports and replaces the others with its defaults.
    func fitted(to capabilities: ScannerCapabilities) -> ScanSettings {
        var result = self
        if let wanted = resolution ?? 300 as Int?, !capabilities.resolutions.isEmpty {
            result.resolution = capabilities.resolutions.min { abs($0 - wanted) < abs($1 - wanted) }
        } else { result.resolution = nil }
        if !capabilities.modes.contains(mode ?? "") {
            result.mode = capabilities.modes.first { $0.lowercased().contains("color") } ?? capabilities.modes.first
        }
        if !capabilities.sources.contains(source ?? "") { result.source = capabilities.sources.first }
        if !paper.fits(capabilities.area(for: result.source)) { result.paper = .automatic }
        result.duplex = duplex && capabilities.supportsDuplex
        return result
    }

    /// The settings sent to a device: *automatic* becomes the usual paper of the region for a feeder, whose area
    /// is longer than a sheet, and the whole area otherwise.
    func resolved(for capabilities: ScannerCapabilities, region: String? = Locale.current.region?.identifier)
        -> ScanSettings {
        var result = fitted(to: capabilities)
        guard result.paper == .automatic else { return result }
        let usual = PaperSize.usual(region: region)
        result.paper = result.usesFeeder && usual.fits(capabilities.area(for: result.source)) ? usual : .maximum
        return result
    }

    /// Whether the chosen source can deliver several pages.
    var usesFeeder: Bool {
        let name = (source ?? "").lowercased()
        return name.contains("adf") || name.contains("feeder")
    }
}

enum PaperSize: String, CaseIterable, Codable, Sendable {
    case automatic, maximum, a4, a5, a6, letter, legal

    static func usual(region: String?) -> PaperSize {
        ["US", "CA", "MX"].contains(region ?? "") ? .letter : .a4
    }

    var millimetres: CGSize? {
        switch self {
        case .automatic, .maximum: nil
        case .a4: CGSize(width: 210, height: 297)
        case .a5: CGSize(width: 148, height: 210)
        case .a6: CGSize(width: 105, height: 148)
        case .letter: CGSize(width: 215.9, height: 279.4)
        case .legal: CGSize(width: 215.9, height: 355.6)
        }
    }

    /// Offered only when the device's area can hold it (with a millimetre of tolerance).
    func fits(_ area: CGSize?) -> Bool {
        guard let size = millimetres else { return true }
        guard let area else { return false }
        return size.width <= area.width + 1 && size.height <= area.height + 1
    }

    var title: String {
        switch self {
        case .automatic: L10n.t("scan.paper.automatic")
        case .maximum: L10n.t("scan.paper.maximum")
        default: rawValue.capitalized
        }
    }
}

/// A scanned page held in memory.
struct ScannedPage: Identifiable, Sendable {
    let id = UUID()
    var box: ImageBox
    var dpi: Int
}

enum ScannerError: Error, Equatable {
    case dependencyMissing, timedOut, noPages, unsupported
    /// The provider's own message.
    case failed(String)
}

/// One way of reaching scanners. New protocols are added by implementing this and registering it.
protocol ScannerProvider: Sendable {
    var id: String { get }
    /// When two providers list the same device, the higher priority wins.
    var priority: Int { get }
    /// Nil when usable, otherwise what is missing, in the user's language.
    func unavailableReason() async -> String?
    func discover() async throws -> [ScannerDevice]
    func capabilities(of device: ScannerDevice) async throws -> ScannerCapabilities
    /// Returns the pages in order. Cancelling the task cancels the scan.
    func scan(_ device: ScannerDevice, settings: ScanSettings,
              progress: @escaping @Sendable (_ page: Int, _ fraction: Double?) -> Void) async throws -> [ScannedPage]
}

struct ScannerRegistry: Sendable {
    var providers: [ScannerProvider]

    struct Discovery: Sendable {
        var devices: [ScannerDevice] = []
        /// Provider identifier and why it contributed nothing.
        var problems: [String: String] = [:]
    }

    /// Compares names without serial numbers in parentheses, punctuation and case.
    static func identity(_ name: String) -> String {
        name.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Removes devices a provider of higher priority already lists. Equal names within one provider stay.
    static func deduplicated(_ found: [(priority: Int, devices: [ScannerDevice])]) -> [ScannerDevice] {
        var seen = Set<String>(), result: [ScannerDevice] = []
        for group in found.sorted(by: { $0.priority > $1.priority }) {
            result += group.devices.filter { !seen.contains(identity($0.name)) }
            seen.formUnion(group.devices.map { identity($0.name) })
        }
        return result
    }

    func discover() async -> Discovery {
        await withTaskGroup(of: (String, Int, [ScannerDevice], String?).self) { group in
            for provider in providers {
                group.addTask {
                    if let reason = await provider.unavailableReason() {
                        return (provider.id, provider.priority, [], reason)
                    }
                    do { return (provider.id, provider.priority, try await provider.discover(), nil) }
                    catch { return (provider.id, provider.priority, [], ScannerRegistry.describe(error)) }
                }
            }
            var found: [(Int, [ScannerDevice])] = [], result = Discovery()
            for await (id, priority, devices, problem) in group {
                found.append((priority, devices))
                result.problems[id] = problem
            }
            result.devices = Self.deduplicated(found.map { (priority: $0.0, devices: $0.1) })
            return result
        }
    }

    func provider(for device: ScannerDevice) -> ScannerProvider? { providers.first { $0.id == device.providerID } }

    static func describe(_ error: Error) -> String {
        switch error as? ScannerError {
        case .dependencyMissing: L10n.t("scan.error.dependency")
        case .timedOut: L10n.t("scan.error.timeout")
        case .noPages: L10n.t("scan.error.noPages")
        case .unsupported: L10n.t("scan.error.unsupported")
        case .failed(let message): message
        case nil: error.localizedDescription
        }
    }
}
