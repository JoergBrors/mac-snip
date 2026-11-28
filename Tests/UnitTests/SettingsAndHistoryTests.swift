import XCTest
@testable import MacSnip

final class SettingsAndHistoryTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        suite = "MacSnipTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testDefaults() {
        let s = UserDefaultsSettingsRepository(defaults: defaults).load()
        XCTAssertEqual(s.shortcut, .defaultShortcut)
        XCTAssertTrue(s.copyToClipboard)
        XCTAssertFalse(s.autoSave)
        XCTAssertFalse(s.historyEnabled)
        XCTAssertEqual(s.format, .png)
    }

    func testPersistenceRoundTrip() {
        var s = AppSettings()
        s.delaySeconds = 10; s.autoSave = true; s.format = .jpeg; s.saveDirectoryPath = "/tmp/x"
        UserDefaultsSettingsRepository(defaults: defaults).save(s)
        XCTAssertEqual(UserDefaultsSettingsRepository(defaults: defaults).load(), s)
    }

    func testLastCapturePersistence() {
        let repo = UserDefaultsSettingsRepository(defaults: defaults)
        let record = LastCaptureRecord(mode: .region, rect: CGRect(x: -5, y: 2, width: 3, height: 4), displayID: 9)
        repo.saveLastCapture(record)
        XCTAssertEqual(repo.loadLastCapture(), record)
        repo.saveLastCapture(nil)
        XCTAssertNil(repo.loadLastCapture())
    }

    func testMigrationFromVersion0() {
        let s = SettingsMigrator.decode(Data(#"{"delay":5,"autoSave":true,"unknown":1}"#.utf8))
        XCTAssertEqual(s.delaySeconds, 5)
        XCTAssertTrue(s.autoSave)
        XCTAssertEqual(s.schemaVersion, AppSettings.currentSchemaVersion)
    }

    private func migrated(version: Int, key: Int, modifiers: UInt32) -> Shortcut {
        let json = #"{"schemaVersion":\#(version),"shortcut":{"keyCode":\#(key),"modifiers":\#(modifiers)}}"#
        return SettingsMigrator.decode(Data(json.utf8)).shortcut
    }

    func testFormerDefaultShortcutsAreReplaced() {
        XCTAssertEqual(migrated(version: 1, key: 12, modifiers: Shortcut.option), .defaultShortcut)
        XCTAssertEqual(migrated(version: 2, key: 13, modifiers: Shortcut.option), .defaultShortcut)
    }

    func testChosenShortcutsAreKept() {
        XCTAssertEqual(migrated(version: 1, key: 12, modifiers: Shortcut.command),
                       Shortcut(keyCode: 12, modifiers: Shortcut.command))
        // Option+Q in version 2 and Option+W in version 3 were deliberate choices.
        XCTAssertEqual(migrated(version: 2, key: 12, modifiers: Shortcut.option),
                       Shortcut(keyCode: 12, modifiers: Shortcut.option))
        XCTAssertEqual(migrated(version: 3, key: 13, modifiers: Shortcut.option),
                       Shortcut(keyCode: 13, modifiers: Shortcut.option))
    }

    func testWrongTypesAndEnumsFallBackIndividually() {
        let s = SettingsMigrator.decode(Data(#"{"delaySeconds":"x","format":"bmp","autoSave":true}"#.utf8))
        XCTAssertEqual(s.delaySeconds, 0)
        XCTAssertEqual(s.format, .png)
        XCTAssertTrue(s.autoSave)
    }

    func testCorruptDataYieldsDefaults() {
        XCTAssertEqual(SettingsMigrator.decode(Data("garbage".utf8)), AppSettings())
    }

    func testValidationClamps() {
        var s = AppSettings()
        s.delaySeconds = 999; s.jpegQuality = -1; s.filenameTemplate = " "; s.borderColorHex = "red"
        s.shortcut = Shortcut(keyCode: 12, modifiers: 0)
        let v = s.validated()
        XCTAssertEqual(v.delaySeconds, 60)
        XCTAssertEqual(v.jpegQuality, 0.1)
        XCTAssertEqual(v.filenameTemplate, AppSettings.defaultFilenameTemplate)
        XCTAssertEqual(v.borderColorHex, "#0A84FF")
        XCTAssertEqual(v.shortcut, .defaultShortcut)
    }

    private func entry(daysAgo: Double, now: Date) -> HistoryEntry {
        HistoryEntry(id: UUID(), date: now.addingTimeInterval(-daysAgo * 86_400), mode: .region, width: 1, height: 1,
                     format: .png, filePath: nil, status: .success)
    }

    func testRetention() {
        let now = Date()
        let entries = [entry(daysAgo: 40, now: now), entry(daysAgo: 2, now: now),
                       entry(daysAgo: 1, now: now), entry(daysAgo: 3, now: now)]
        let kept = HistoryRetention.apply(entries, maxEntries: 2, retentionDays: 30, now: now)
        XCTAssertEqual(kept, [entries[2], entries[1]])
    }

    func testHistoryRepositoryKeepsSavedFiles() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let shot = dir.appendingPathComponent("a.png")
        try Data([1]).write(to: shot)
        let file = dir.appendingPathComponent("history.json")
        var e = entry(daysAgo: 0, now: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()))
        e.filePath = shot.path
        await ScreenshotHistoryRepository(fileURL: file).add(e, maxEntries: 5, retentionDays: 5)
        let reloaded = ScreenshotHistoryRepository(fileURL: file)
        let all = await reloaded.all()
        XCTAssertEqual(all, [e])
        await reloaded.clear()
        let empty = await reloaded.all()
        XCTAssertTrue(empty.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: shot.path))
    }

    func testLocalizationsAreComplete() throws {
        func table(_ lang: String) throws -> [String: String] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: "Localizable", ofType: "strings",
                                                      inDirectory: nil, forLocalization: lang))
            return try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
        }
        let en = try table("en"), de = try table("de")
        XCTAssertEqual(Set(en.keys), Set(de.keys))
        for (key, value) in en {
            for token in ["%@", "%ld"] {
                XCTAssertEqual(value.components(separatedBy: token).count,
                               de[key]?.components(separatedBy: token).count, key)
            }
        }
        let enumKeys = CaptureMode.allCases.map(\.titleKey) + DelayTiming.allCases.map(\.titleKey)
            + DirectoryStructure.allCases.map(\.titleKey) + ClipboardMode.allCases.map(\.titleKey)
            + AppearanceMode.allCases.map(\.titleKey) + AppLanguage.allCases.map(\.titleKey)
        for key in enumKeys { XCTAssertNotNil(en[key], key) }
        XCTAssertEqual(L10n.t("menu.captureRegion", in: "de"), "Bildschirmausschnitt erfassen")
    }
}
