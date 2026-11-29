import Foundation

/// A network scanner entered by the user: a SANE backend and one line of its configuration file.
struct SANEManualDevice: Equatable, Sendable {
    var backend: String
    var line: String

    /// Backend names are plain identifiers; the line must be a single line.
    var isValid: Bool {
        backend.range(of: "^[a-z0-9_-]{1,40}$", options: .regularExpression) != nil
            && !line.trimmingCharacters(in: .whitespaces).isEmpty && line.count <= 300
            && !line.contains { $0.isNewline }
    }
}

enum SANEParser {
    /// Output of `scanimage -f "%d<TAB>%v %m%n"`.
    static func devices(_ output: String, providerID: String) -> [ScannerDevice] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2, !parts[0].isEmpty else { return nil }
            return ScannerDevice(id: "\(providerID):\(parts[0])", providerID: providerID, localID: parts[0],
                                 name: parts[1].trimmingCharacters(in: .whitespaces))
        }
    }

    /// Reads the option list of `scanimage -d <device> -A`. Inactive options are ignored.
    static func capabilities(_ output: String) -> ScannerCapabilities {
        var result = ScannerCapabilities()
        var width: Double?, height: Double?
        for raw in output.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("-"), !line.contains("[inactive]") else { continue }
            if let bracket = line.range(of: " [", options: .backwards) { line = String(line[..<bracket.lowerBound]) }
            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let name = parts[0], value = parts[1]
            switch name {
            case "--resolution": result.resolutions = resolutions(value)
            case "--mode": result.modes = choices(value)
            case "--source":
                result.sources = choices(value)
                result.supportsDuplex = false // duplex appears as a source of its own and is chosen there
            case "-x": width = upperBound(value)
            case "-y": height = upperBound(value)
            default: break
            }
        }
        if let width, let height { result.maximumArea = CGSize(width: width, height: height) }
        return result
    }

    private static func choices(_ value: String) -> [String] {
        value.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Either a list ("75|150|300dpi") or a range ("50..1200dpi (in steps of 1)").
    static func resolutions(_ value: String) -> [Int] {
        let text = value.components(separatedBy: " (")[0].replacingOccurrences(of: "dpi", with: "")
            .replacingOccurrences(of: "auto|", with: "")
        if text.contains("..") {
            let bounds = text.components(separatedBy: "..").compactMap { Int($0) }
            guard bounds.count == 2 else { return [] }
            return [75, 100, 150, 200, 300, 600, 1200, 2400].filter { $0 >= bounds[0] && $0 <= bounds[1] }
        }
        return text.split(separator: "|").compactMap { Int($0) }
    }

    private static func upperBound(_ value: String) -> Double? {
        let range = value.components(separatedBy: "mm")[0]
        return range.components(separatedBy: "..").last.flatMap(Double.init)
    }

    /// The last "Progress: 42.0%" in a chunk of diagnostic output.
    static func progress(_ chunk: String) -> Double? {
        // scanimage rewrites one line, separated by carriage returns.
        for part in chunk.components(separatedBy: "Progress:").reversed() {
            guard let end = part.firstIndex(of: "%"),
                  let value = Double(part[..<end].trimmingCharacters(in: .whitespaces)) else { continue }
            return min(max(value / 100, 0), 1)
        }
        return nil
    }
}

/// Uses an installed SANE (`scanimage`) as a separate program. Nothing of SANE is linked or bundled.
struct SANEProvider: ScannerProvider {
    let id = "sane"
    let priority = 10
    static let searchPaths = ["/opt/homebrew/bin/scanimage", "/usr/local/bin/scanimage", "/opt/local/bin/scanimage"]
    static let maximumPages = 100
    /// `scanimage` ends a batch with this status when the document feeder is empty.
    static let outOfDocuments: Int32 = 7

    var runner: ProcessRunning = ProcessRunner()
    var executable: @Sendable () -> URL? = {
        SANEProvider.searchPaths.first { FileManager.default.isExecutableFile(atPath: $0) }.map(URL.init(fileURLWithPath:))
    }
    var manual: @Sendable () async -> SANEManualDevice? = { nil }
    /// MacSnip's own SANE configuration; the system configuration is never changed.
    var configurationDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MacSnip/sane", isDirectory: true)

    func unavailableReason() async -> String? {
        executable() == nil ? L10n.t("scan.sane.missing") : nil
    }

    /// With a manual entry SANE reads MacSnip's configuration, otherwise the installed one.
    private func environment() async throws -> [String: String] {
        var environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LANG": "C"]
        guard let manual = await manual(), manual.isValid else { return environment }
        let files = FileManager.default
        try files.createDirectory(at: configurationDirectory, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        try "\(manual.backend)\n".write(to: configurationDirectory.appendingPathComponent("dll.conf"),
                                        atomically: true, encoding: .utf8)
        try "\(manual.line)\n".write(to: configurationDirectory.appendingPathComponent("\(manual.backend).conf"),
                                     atomically: true, encoding: .utf8)
        environment["SANE_CONFIG_DIR"] = configurationDirectory.path
        return environment
    }

    private func run(_ arguments: [String], timeout: Duration,
                     onError: @escaping @Sendable (String) -> Void = { _ in }) async throws -> ProcessResult {
        guard let program = executable() else { throw ScannerError.dependencyMissing }
        return try await runner.run(program, arguments: arguments, environment: try await environment(),
                                    timeout: timeout, onError: onError)
    }

    private static func message(_ result: ProcessResult) -> ScannerError {
        let line = result.errorOutput.split(whereSeparator: \.isNewline)
            .last { !$0.hasPrefix("Progress") }.map(String.init) ?? "scanimage \(result.status)"
        return .failed(String(line.prefix(300)))
    }

    func discover() async throws -> [ScannerDevice] {
        let result = try await run(["-f", "%d\t%v %m%n"], timeout: .seconds(60))
        guard result.status == 0 else { throw Self.message(result) }
        return SANEParser.devices(result.output, providerID: id)
    }

    func capabilities(of device: ScannerDevice) async throws -> ScannerCapabilities {
        let result = try await run(["-d", device.localID, "-A"], timeout: .seconds(60))
        guard result.status == 0 else { throw Self.message(result) }
        var capabilities = SANEParser.capabilities(result.output)
        // The option list describes the current source only, so ask once per source.
        for source in capabilities.sources {
            try Task.checkCancellation()
            let answer = try await run(["-d", device.localID, "--source", source, "-A"], timeout: .seconds(60))
            if answer.status == 0, let area = SANEParser.capabilities(answer.output).maximumArea {
                capabilities.sourceAreas[source] = area
            }
        }
        // For a source that did not answer, only what every other one can hold is offered.
        if let smallest = capabilities.sourceAreas.values.min(by: { $0.height < $1.height }) {
            capabilities.maximumArea = smallest
        }
        return capabilities
    }

    static func arguments(device: ScannerDevice, settings: ScanSettings, directory: URL) -> [String] {
        var arguments = ["-d", device.localID, "--format=tiff", "--progress"]
        if let source = settings.source { arguments += ["--source", source] }
        if let mode = settings.mode { arguments += ["--mode", mode] }
        if let resolution = settings.resolution { arguments += ["--resolution", String(resolution)] }
        if let size = settings.paper.millimetres {
            // Feeders may guide the sheet in the middle: limit only the length there, never cut a side.
            if !settings.usesFeeder { arguments += ["-x", String(format: "%.0f", size.width.rounded(.down))] }
            arguments += ["-y", String(format: "%.0f", size.height.rounded(.down))]
        }
        if settings.usesFeeder {
            arguments += ["--batch=\(directory.path)/page-%04d.tif", "--batch-count=\(maximumPages)"]
        } else {
            arguments += ["-o", directory.appendingPathComponent("page-0001.tif").path]
        }
        return arguments
    }

    func scan(_ device: ScannerDevice, settings: ScanSettings,
              progress: @escaping @Sendable (Int, Double?) -> Void) async throws -> [ScannedPage] {
        let files = FileManager.default
        // Scans exist on disk only until they are loaded.
        let directory = files.temporaryDirectory.appendingPathComponent("macsnip-scan-\(UUID().uuidString)")
        try files.createDirectory(at: directory, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: directory) }
        let result = try await run(
            Self.arguments(device: device, settings: settings, directory: directory), timeout: .seconds(600)
        ) { chunk in
            let scanned = (try? FileManager.default.contentsOfDirectory(atPath: directory.path).count) ?? 0
            if let fraction = SANEParser.progress(chunk) { progress(max(scanned, 1), fraction) }
        }
        try Task.checkCancellation()
        let finished = result.status == 0 || (settings.usesFeeder && result.status == Self.outOfDocuments)
        guard finished else { throw Self.message(result) }
        let names = try files.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".tif") }.sorted()
        let pages = names.compactMap { name -> ScannedPage? in
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)),
                  let box = ImageBox.decode(data) else { return nil }
            return ScannedPage(box: ImageBox(image: box.image), dpi: settings.resolution ?? 150)
        }
        guard !pages.isEmpty else { throw ScannerError.noPages }
        return pages
    }
}
