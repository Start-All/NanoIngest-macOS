import XCTest
@testable import NanoIngestCore

final class SettingsTests: XCTestCase {
    func testMalformedAndNewerSettingsAreNeverReplacedDuringLoad() throws {
        let f = try ImportFixture()
        let file = SettingsFile(url: f.root.appendingPathComponent("settings"))
        XCTAssertFalse(try file.load().notificationsEnabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        for content in ["{", "{}", #"{"unrelated":true}"#, #"{"schemaVersion":99,"profiles":[]}"#,
                        #"{"schemaVersion":4,"profiles":null}"#, #"{"profiles":[],"stagingLimitGB":-1}"#] {
            let data = Data(content.utf8)
            try data.write(to: file.url)
            XCTAssertThrowsError(try file.load())
            XCTAssertEqual(try Data(contentsOf: file.url), data)
        }
    }

    func testInvalidSettingsCannotOverwriteAReadableBackup() throws {
        let f = try ImportFixture()
        let file = SettingsFile(url: f.root.appendingPathComponent("configuration.json"))
        try file.save(f.configuration)
        let original = try Data(contentsOf: file.url)
        var invalid = f.configuration
        invalid.stagingLimitGB = -1
        XCTAssertThrowsError(try file.save(invalid))
        invalid = f.configuration
        invalid.profiles.append(invalid.profiles[0])
        XCTAssertThrowsError(try file.save(invalid))
        XCTAssertEqual(try Data(contentsOf: file.url), original)
    }

    func testPrivateSettingsAndOptInBackup() throws {
        let f = try ImportFixture()
        var settings = f.configuration
        let fixtureValue = UUID().uuidString
        settings.telegram = TelegramSettings(enabled: true, botToken: fixtureValue, chatID: fixtureValue)
        let file = SettingsFile(url: f.root.appendingPathComponent("backup"))
        try file.export(settings)
        let safe = try file.read()
        XCTAssertFalse(safe.telegram.enabled)
        XCTAssertTrue(safe.telegram.botToken.isEmpty)
        XCTAssertTrue(safe.telegram.chatID.isEmpty)
        XCTAssertEqual(safe.profiles, settings.profiles)
        let mode = try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
        try file.export(settings, includeTelegram: true)
        XCTAssertEqual(try file.read(), settings)
    }

    func testRemountAddressContainsOnlyServerPortAndShare() throws {
        var components = try XCTUnwrap(URLComponents(string: "smb://nas.example/Media%20Library/Project"))
        components.user = UUID().uuidString
        components.password = UUID().uuidString
        components.query = "preview=1"
        components.fragment = "section"
        let share = try XCTUnwrap(SMBShare(try XCTUnwrap(components.string)))
        XCTAssertEqual(share.url.absoluteString, "smb://nas.example/Media%20Library")
        XCTAssertEqual(share.discoveryName(override: ""), "nas")
        XCTAssertEqual(share.discoveryName(override: " Sample "), "Sample")
        XCTAssertEqual(share, SMBShare("NAS.EXAMPLE/media library"))
        components.host = "nas.example" + ".local"
        XCTAssertEqual(share, SMBShare(try XCTUnwrap(components.string)))
        components.port = 4444
        XCTAssertNotEqual(share, SMBShare(try XCTUnwrap(components.string)))
        for bad in ["", "file:///Media", "https://nas.example/Media", "nas.example/", "nas.example/%2f",
                    "nas.example/../Media", "nas.example:99999/Media", "nas.example%00/Media",
                    "nas.example:9999999999999999999999999/Media", "nas.example:/Media"] {
            XCTAssertNil(SMBShare(bad))
        }
    }

    func testConnectionGateDeduplicatesAutomaticRequestsButHonorsManualIntent() throws {
        var gate = ConnectionGate()
        let target = try XCTUnwrap(SMBShare("nas.example/Media"))
        XCTAssertTrue(gate.request(target, manual: false, mounted: false, now: 1))
        XCTAssertFalse(gate.request(target, manual: false, mounted: false, now: 30))
        XCTAssertTrue(gate.request(target, manual: false, mounted: false, now: 31))
        XCTAssertTrue(gate.request(target, manual: true, mounted: false, now: 32))
        XCTAssertFalse(gate.request(target, manual: true, mounted: true, now: 70))
    }
}
