import XCTest
@testable import NanoIngestCore

final class MetadataTests: XCTestCase {
    private func bytes<T: FixedWidthInteger>(_ value: T) -> Data {
        withUnsafeBytes(of: value.bigEndian) { Data($0) }
    }

    private func atom(_ name: String, _ data: Data, extended: Bool = false) -> Data {
        let header = bytes(extended ? UInt32(1) : UInt32(data.count + 8)) + Data(name.utf8)
        return extended ? header + bytes(UInt64(data.count + 16)) + data : header + data
    }

    func testMovieCreationDatesIncludeExtendedHeadersAnd64BitTime() throws {
        let f = try ImportFixture()
        let seconds = UInt64(ImportFixture.stamp.timeIntervalSince1970) + 2_082_844_800
        for version: UInt8 in [0, 1] {
            let time = version == 1 ? bytes(seconds) : bytes(UInt32(seconds))
            let payload = Data([version, 0, 0, 0]) + time
            let header = atom("mvhd", payload, extended: version == 1)
            let content = atom("ftyp", Data()) + atom("mdat", Data([7])) + atom("moov", header, extended: true)
            let file = try f.clip("Movie\(version).Mov", data: content)
            XCTAssertEqual(MediaDateReader.mp4CreationDate(for: file), ImportFixture.stamp)
        }
    }

    func testDamagedHeadersCannotCrossAtomBoundariesOrOverflow() throws {
        let f = try ImportFixture()
        let time = bytes(UInt32(3_850_070_400))
        let tiny = atom("mvhd", Data([0, 0, 0, 0]))
        let huge = bytes(UInt32(1)) + Data("moov".utf8) + bytes(UInt64.max)
        let broken = [
            atom("moov", tiny + time),
            atom("moov", atom("mvhd", Data([2, 0, 0, 0]) + time)),
            atom("moov", atom("mvhd", Data([1, 0, 0, 0]) + time)),
            atom("free", Data()) + huge,
            atom("moov", bytes(UInt32(1)) + Data("mvhd".utf8)) + bytes(UInt64(32)),
            bytes(UInt32(3)) + Data("moov".utf8), Data([1, 2, 3])
        ]
        for (index, data) in broken.enumerated() {
            let url = try f.clip("DJI_20260208_120100_\(index).mp4", data: data)
            XCTAssertNil(MediaDateReader.mp4CreationDate(for: url))
            XCTAssertEqual(MediaDateReader.bestDate(for: url, strategy: .mediaThenCreated),
                           MediaDateReader.dateFromFilename(url.lastPathComponent))
        }
    }

    func testFilenameDatesRejectImpossibleValuesAndKeepLocalNoon() throws {
        for name in ["2026-02-29.mov", "20260231_235959.mp4", "20260311_251200.MOV",
                     "20260311_126000.mp4", "20260311_120060.mp4", "20260311_350000.mov", "1202603110"] {
            XCTAssertNil(MediaDateReader.dateFromFilename(name))
        }
        let leapDay = try XCTUnwrap(MediaDateReader.dateFromFilename("样片_2024-02-29.mp4"))
        let parts = Calendar(identifier: .gregorian).dateComponents(in: .current, from: leapDay)
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour], [2024, 2, 29, 12])
    }

    func testNamingPreviewAndRealImportUseSameZoneAndLiteralCameraName() throws {
        let rule = IngestProfile(folderTemplate: "{yyyy}/{MM}/{dd}",
                                 filenameTemplate: "{yyyyMMdd}-{HHmmss}-{originalName}",
                                 timeZoneIdentifier: "America/Los_Angeles")
        let source = URL(fileURLWithPath: "shot-{extension}.MOV")
        let expected = "2025/12/31/20251231-160000-shot-{extension}.MOV"
        let path = try TemplateRenderer.path(for: rule, date: ImportFixture.stamp, sourceURL: source)
        XCTAssertEqual(path, expected)
        let preview = TemplateRenderer.previewPath(folderTemplate: rule.folderTemplate,
            filenameTemplate: rule.filenameTemplate, date: ImportFixture.stamp,
            sourceFilename: source.lastPathComponent, timeZoneIdentifier: rule.timeZoneIdentifier)
        XCTAssertEqual(preview, expected)
    }

    func testOlderPartialConfigurationInheritsDefaultsAndRoundTripsAllOptions() throws {
        let data = Data(#"{"profiles":[{"source":{"volumeName":"Test"}}]}"#.utf8)
        let old = try JSONDecoder().decode(AppConfiguration.self, from: data)
        XCTAssertEqual(old.interfaceMode, .advanced)
        XCTAssertTrue(old.notificationsEnabled)
        XCTAssertEqual(old.profiles.first?.source.fileExtensions, ["mp4", "mov"])
        XCTAssertEqual(old.profiles.first?.source.volumeName, "Test")
        XCTAssertEqual(old.profiles.first?.verification, .sha256)
        var settings = AppConfiguration()
        settings.profiles[0].autoEjectWhenNoMedia = true
        settings.profiles.append(IngestProfile(name: "Second", transferMode: .directOnly, conflictPolicy: .skip))
        settings.telegram.notifyOnStagingFlush = false
        settings.stagingLimitGB = 0
        let json = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppConfiguration.self, from: json), settings)
        settings.profiles.append(settings.profiles[0])
        let ambiguous = try JSONEncoder().encode(settings)
        XCTAssertThrowsError(try JSONDecoder().decode(AppConfiguration.self, from: ambiguous))
    }
}
