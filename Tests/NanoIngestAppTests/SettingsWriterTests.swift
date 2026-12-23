import XCTest
import NanoIngestCore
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
}
