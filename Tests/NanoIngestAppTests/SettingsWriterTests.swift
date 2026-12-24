import XCTest
@testable import NanoIngestCore
@testable import NanoIngestApp

final class SettingsWriterTests: XCTestCase {
    @MainActor
    func testFinalEditsAndExplicitReplacementsWinOverDelayedSaves() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = SettingsFile(url: directory.appendingPathComponent("settings"))
        let writer = SettingsWriter(file: file)
        var edited = AppConfiguration()
        for limit in 1...80 {
            edited.stagingLimitGB = limit
            writer.enqueue(edited) { XCTFail($0) }
        }
        try writer.flush()
        XCTAssertEqual(try file.read(), edited)

        writer.enqueue(edited) { XCTFail($0) }
        let replacement = AppConfiguration()
        try writer.replace(with: replacement)
        try await Task.sleep(for: .milliseconds(420))
        XCTAssertEqual(try file.read(), replacement)
    }

    @MainActor
    func testIncompleteSettingsPauseAutomationWithoutChangingStoredData() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("configuration.json")
        let data = try JSONEncoder().encode(AppConfiguration(importOnConnect: false))
        var incomplete = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        incomplete.removeValue(forKey: "importOnConnect")
        let original = try JSONSerialization.data(withJSONObject: incomplete)
        try original.write(to: url)

        let model = AppModel(dataDirectory: directory)
        XCTAssertNotNil(model.configurationIssue)
        XCTAssertFalse(model.canToggleAutomaticImport)
        XCTAssertFalse(model.canScan)
        XCTAssertFalse(model.canResume)
        model.configuration.notificationsEnabled = true
        try model.flushSettings()
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    @MainActor
    func testEmptyRuleBackupCannotReplaceTheCurrentSettings() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let current = SettingsFile(url: directory.appendingPathComponent("configuration.json"))
        let original = AppConfiguration(importOnConnect: false)
        try current.save(original)
        let bytes = try Data(contentsOf: current.url)
        let model = AppModel(dataDirectory: directory)
        let backup = SettingsFile(url: directory.appendingPathComponent("backup.json"))
        let empty = AppConfiguration(profiles: [])
        try JSONEncoder().encode(empty).write(to: backup.url)

        XCTAssertThrowsError(try backup.read())
        XCTAssertThrowsError(try model.installConfiguration(empty))
        XCTAssertEqual(model.configuration, original)
        XCTAssertEqual(try Data(contentsOf: current.url), bytes)
        XCTAssertNotNil(model.primaryProfile)
    }

    @MainActor
    func testApplicationProtectsUnreadableSettingsUntilExplicitReplacement() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = SettingsFile(url: directory.appendingPathComponent("configuration.json"))
        let corrupt = Data("broken".utf8)
        try corrupt.write(to: file.url)
        let model = AppModel(dataDirectory: directory)
        XCTAssertNotNil(model.configurationIssue)
        model.configuration.stagingLimitGB = 37
        try model.flushSettings()
        XCTAssertEqual(try Data(contentsOf: file.url), corrupt)
        let restored = AppConfiguration(stagingLimitGB: 20)
        try model.installConfiguration(restored)
        try model.flushSettings()
        XCTAssertEqual(try file.read(), restored)
        XCTAssertNil(model.configurationIssue)
    }

    @MainActor
    func testFailedSettingsReplacementLeavesTheOriginalLedgerUntouched() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = SettingsFile(url: directory.appendingPathComponent("configuration.json"))
        try FileManager.default.createDirectory(at: settings.url, withIntermediateDirectories: true)
        let ledger = directory.appendingPathComponent("ledger.json")
        let bytes = Data("[]".utf8)
        try bytes.write(to: ledger)
        let writer = SettingsWriter(file: settings)
        do {
            try await writer.reset(to: AppConfiguration(), database: ImportDatabase(baseURL: directory))
            XCTFail("A directory cannot be replaced with settings")
        } catch {
            XCTAssertEqual(try Data(contentsOf: ledger), bytes)
        }
    }

    @MainActor
    func testFailedLedgerResetRollsBackEvenUnreadableSettings() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = SettingsFile(url: directory.appendingPathComponent("configuration.json"))
        let ledger = directory.appendingPathComponent("ledger.json")
        try FileManager.default.createDirectory(at: ledger, withIntermediateDirectories: true)
        let marker = ledger.appendingPathComponent("marker")
        try Data().write(to: marker)
        let writer = SettingsWriter(file: file)
        for original in [nil, Data("unreadable settings".utf8), try JSONEncoder().encode(AppConfiguration())] {
            try original?.write(to: file.url)
            do {
                try await writer.reset(to: AppConfiguration(), database: ImportDatabase(baseURL: directory))
                XCTFail("A directory must not be recursively reset")
            } catch {
                XCTAssertEqual(try? Data(contentsOf: file.url), original)
                XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
            }
        }
    }

    @MainActor
    func testSuccessfulResetReplacesPendingEditsAndClearsPersistedLedger() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = SettingsFile(url: directory.appendingPathComponent("configuration.json"))
        let database = ImportDatabase(baseURL: directory)
        let writer = SettingsWriter(file: file)
        let fresh = AppConfiguration()
        try file.save(AppConfiguration())
        try Data("broken".utf8).write(to: directory.appendingPathComponent("ledger.json"))
        let initialIssue = await database.readError
        XCTAssertNotNil(initialIssue)
        writer.enqueue(AppConfiguration(stagingLimitGB: 12)) { XCTFail($0) }
        try await writer.reset(to: fresh, database: database)
        try writer.flush()
        XCTAssertEqual(try file.read(), fresh)
        let issue = await database.readError
        XCTAssertNil(issue)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("ledger.json").path))
    }

    @MainActor
    func testLateEditsCannotRestoreOldSettingsWhileResetWaitsForTheLedger() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = SettingsFile(url: directory.appendingPathComponent("configuration.json"))
        let database = ImportDatabase(baseURL: directory)
        let writer = SettingsWriter(file: file)
        let fresh = AppConfiguration()
        let old = AppConfiguration(stagingLimitGB: 12)
        try file.save(old)
        let reset = try await database.sessions.perform {
            let reset = Task { @MainActor in try await writer.reset(to: fresh, database: database) }
            let until = ContinuousClock.now.advanced(by: .seconds(5))
            while try file.read() != fresh && ContinuousClock.now < until {
                try await Task.sleep(for: .milliseconds(5))
            }
            XCTAssertEqual(try file.read(), fresh)
            await MainActor.run {
                writer.enqueue(old) { XCTFail($0) }
            }
            return reset
        }
        try await reset.value
        try writer.flush()
        XCTAssertEqual(try file.read(), fresh)
        writer.enqueue(old) { XCTFail($0) }
        try writer.flush()
        XCTAssertEqual(try file.read(), old)
    }

    @MainActor
    func testFailedQuitFlushRetainsPendingSettingsForRetry() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(dataDirectory: directory)
        try FileManager.default.createDirectory(at: model.settings.file.url, withIntermediateDirectories: true)
        model.configuration.stagingLimitGB = 17
        XCTAssertThrowsError(try model.flushSettings())
        try FileManager.default.removeItem(at: model.settings.file.url)
        try model.flushSettings()
        XCTAssertEqual(try model.settings.file.read().stagingLimitGB, 17)
    }

    @MainActor
    func testSettingsExportCannotReplaceLiveStateThroughDirectoryAlias() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let state = base.appendingPathComponent("State")
        let alias = base.appendingPathComponent("Alias")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: state)
        let model = AppModel(dataDirectory: state, preview: AppConfiguration())
        for file in ["configuration.json", "ledger.json", "LEDGER.JSON"] {
            let original = Data("original".utf8)
            try original.write(to: state.appendingPathComponent(file))
            model.presentedError = nil
            model.exportSettings(to: alias.appendingPathComponent(file), includeTelegram: false)
            XCTAssertNotNil(model.presentedError)
            XCTAssertEqual(try Data(contentsOf: state.appendingPathComponent(file)), original)
        }
        let backup = state.appendingPathComponent("backup.json")
        model.presentedError = nil
        model.exportSettings(to: backup, includeTelegram: false)
        XCTAssertNil(model.presentedError)
        XCTAssertEqual(try SettingsFile(url: backup).read(), model.configuration)
    }
}
