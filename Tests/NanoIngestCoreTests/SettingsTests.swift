import XCTest
@testable import NanoIngestCore

final class SettingsTests: XCTestCase {
    func testMalformedAndUnsupportedSettingsAreNeverReplacedDuringLoad() throws {
        let f = try ImportFixture()
        let file = SettingsFile(url: f.root.appendingPathComponent("settings"))
        XCTAssertFalse(try file.load().notificationsEnabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        var cases = ["{", "{}", #"{"unrelated":true}"#, #"{"profiles":[{"source":{"volumeName":"Test"}}]}"#]
            .map { Data($0.utf8) }
        for version in [1, 2, 3, 5, 99] {
            cases.append(try JSONEncoder().encode(AppConfiguration(schemaVersion: version)))
        }
        cases.append(try JSONEncoder().encode(AppConfiguration(stagingLimitGB: -1)))
        for data in cases {
            try data.write(to: file.url)
            XCTAssertThrowsError(try file.load())
            XCTAssertEqual(try Data(contentsOf: file.url), data)
        }
    }

    func testMissingFieldsCannotSilentlyEnableAutomationOrReplaceRuleIdentity() throws {
        let original = AppConfiguration(importOnConnect: false)
        let data = try JSONEncoder().encode(original)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        func reject(_ value: [String: Any]) throws {
            let bytes = try JSONSerialization.data(withJSONObject: value)
            XCTAssertThrowsError(try JSONDecoder().decode(AppConfiguration.self, from: bytes))
        }

        // Some earlier releases also wrote schema 4, but had no importOnConnect field.
        for key in ["schemaVersion", "profiles", "importOnConnect", "notificationsEnabled", "telegram"] {
            var partial = object
            partial.removeValue(forKey: key)
            try reject(partial)
        }
        var partial = object
        partial["profiles"] = NSNull()
        try reject(partial)
        let completeRules = try XCTUnwrap(object["profiles"] as? [[String: Any]])
        var rules = completeRules
        rules[0]["source"] = ["volumeName": "Test"]
        partial["profiles"] = rules
        try reject(partial)
        rules = completeRules
        rules[0].removeValue(forKey: "id")
        partial["profiles"] = rules
        try reject(partial)
        partial = object
        partial["telegram"] = ["enabled": true]
        try reject(partial)
    }

    func testReleasedSettingsKeepOptionalBookmarksAndIgnoreUnusedFields() throws {
        let f = try ImportFixture()
        let file = SettingsFile(url: f.root.appendingPathComponent("backup"))
        var original = f.configuration
        original.importOnConnect = false
        original.profiles[0].destination.bookmarkData = Data([1, 2, 3])
        let data = try JSONEncoder().encode(original)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["interfaceMode"] = "advanced"
        object["unused"] = true
        let backup = try JSONSerialization.data(withJSONObject: object)
        try backup.write(to: file.url)
        XCTAssertEqual(try file.read(), original)
        XCTAssertEqual(try Data(contentsOf: file.url), backup)
    }

    func testInvalidSettingsCannotOverwriteAReadableBackup() throws {
        let f = try ImportFixture()
        let file = SettingsFile(url: f.root.appendingPathComponent("configuration.json"))
        try file.save(f.configuration)
        let original = try Data(contentsOf: file.url)
        var invalid = f.configuration
        invalid.schemaVersion = 3
        XCTAssertThrowsError(try file.export(invalid))
        invalid = f.configuration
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
