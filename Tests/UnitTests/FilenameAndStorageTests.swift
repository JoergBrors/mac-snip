import XCTest
@testable import MacSnip

final class FilenameAndStorageTests: XCTestCase {
    private var dir: URL!
    private let utc = TimeZone(identifier: "UTC")!
    private let context = FilenameContext(date: Date(timeIntervalSince1970: 1_700_000_000.123), sequence: 7,
                                          mode: .window, displayID: 3, width: 640, height: 480)

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("MacSnipTests-\(UUID().uuidString)")
    }
    override func tearDown() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        try? FileManager.default.removeItem(at: dir)
    }

    private func request(_ directory: URL, structure: DirectoryStructure = .single) -> SaveRequest {
        SaveRequest(directory: directory, structure: structure, template: "shot", format: .png, context: context)
    }

    func testDefaultTemplate() {
        XCTAssertEqual(FilenameGenerator.makeBaseName(template: AppSettings.defaultFilenameTemplate,
                                                      context: context, timeZone: utc),
                       "MacSnip_2023-11-14_22-13-20-123")
    }

    func testAllTokens() {
        XCTAssertEqual(FilenameGenerator.makeBaseName(template: "{seq}_{mode}_{display}_{width}x{height}",
                                                      context: context), "0007_window_3_640x480")
    }

    func testSanitizing() {
        XCTAssertEqual(FilenameGenerator.sanitize("../a/b:c"), "_a_b_c")
        XCTAssertEqual(FilenameGenerator.sanitize("..."), "MacSnip")
        XCTAssertEqual(FilenameGenerator.sanitize(String(repeating: "x", count: 500)).count, 200)
    }

    func testSubdirectories() {
        let d = context.date
        XCTAssertEqual(FilenameGenerator.subdirectoryComponents(structure: .single, date: d, timeZone: utc), [])
        XCTAssertEqual(FilenameGenerator.subdirectoryComponents(structure: .yearMonthDay, date: d, timeZone: utc),
                       ["2023", "11", "14"])
    }

    func testCollisionsNeverOverwrite() async throws {
        let storage = FileStorageService()
        let a = try await storage.save(data: Data([1]), request: request(dir))
        let b = try await storage.save(data: Data([2]), request: request(dir))
        XCTAssertEqual(a.lastPathComponent, "shot.png")
        XCTAssertEqual(b.lastPathComponent, "shot_1.png")
        XCTAssertEqual(try Data(contentsOf: a), Data([1]))
    }

    func testYearMonthStructureCreated() async throws {
        let url = try await FileStorageService().save(data: Data([1]), request: request(dir, structure: .yearMonth))
        XCTAssertEqual(url.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path, dir.path)
    }

    func testDisconnectedVolume() async {
        let missing = URL(fileURLWithPath: "/Volumes/MacSnip-missing-\(UUID().uuidString)/shots")
        do {
            _ = try await FileStorageService().save(data: Data([1]), request: request(missing))
            XCTFail("expected failure")
        } catch {
            XCTAssertEqual(error as? StorageError, .folderUnavailable(missing.path))
        }
    }

    func testWritePermissionError() async throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        do {
            _ = try await FileStorageService().save(data: Data([1]), request: request(dir))
            XCTFail("expected failure")
        } catch {
            XCTAssertEqual(error as? StorageError, .noWritePermission(dir.path))
        }
    }

    func testErrorMapping() {
        XCTAssertEqual(FileStorageService.map(CocoaError(.fileWriteOutOfSpace), path: "p"), .diskFull)
        XCTAssertEqual(FileStorageService.map(NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC)), path: "p"), .diskFull)
    }

    func testEncodingFormats() throws {
        let encoder = ImageEncodingService()
        for format in ImageFormat.allCases where encoder.supports(format) {
            let data = try encoder.encode(makeImage(), format: format, jpegQuality: 0.8)
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            XCTAssertEqual(CGImageSourceGetType(source) as String?, format.utiIdentifier)
        }
    }
}
