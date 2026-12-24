import XCTest
@testable import NanoIngestCore

final class StorageSafetyTests: XCTestCase {
    func testScanAndCopy() async throws {
        let f = try ImportFixture()
        try f.clip()
        let scanner = try MediaScanner(volume: f.volume, matcher: f.profile.source)
        let clip = try XCTUnwrap(scanner.clips().first)
        let file = try scanner.root.file(clip.pathInFolder)
        let stamp = try file.stamp()
        XCTAssertEqual(clip.modifiedAt, stamp.modified)
        let dest = try XCTUnwrap(MediaFolder.destination(f.profile.destination))
        let plan = try await ImportPlan.camera(clip, in: scanner.root, volume: f.volume, profile: f.profile, database: f.database)
        let result = try XCTUnwrap(plan).copy(into: dest, progress: { _ in })
        XCTAssertEqual(result.status, .imported)
    }

    func testDestinationFolderCannotBeRedirectedAfterItIsOpened() async throws {
        let f = try ImportFixture()
        try f.clip()
        let scanner = try MediaScanner(volume: f.volume, matcher: f.profile.source)
        let clip = try XCTUnwrap(scanner.clips().first)
        let dest = try XCTUnwrap(MediaFolder.destination(f.profile.destination))
        let first = f.root.appendingPathComponent("First")
        try FileManager.default.moveItem(at: f.share, to: first)
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let plan = try await ImportPlan.camera(clip, in: scanner.root, volume: f.volume,
                                               profile: f.profile, database: f.database)
        _ = try XCTUnwrap(plan).copy(into: dest, progress: { _ in })
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.appendingPathComponent("clip.MP4").path))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: f.share.path).isEmpty)
    }

    func testFolderAndSymlinkEscapesStayInsideAuthorizedRoots() async throws {
        let f = try ImportFixture()
        let original = try f.clip()
        f.profile.deleteSourceAfterVerifiedImport = true
        let outside = f.root.appendingPathComponent("Camera sibling")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let shortcut = f.share.appendingPathComponent("Shortcut")
        try FileManager.default.createSymbolicLink(at: shortcut, withDestinationURL: outside)
        for path in ["Shortcut/nested", "safe/ .. / .. /other", "../wrong"] {
            f.profile.folderTemplate = path
            let events = await f.importFiles()
            XCTAssertEqual(events.map(\.status), [.failed])
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.queue.path))
        f.profile.source.authorizationFolder = FolderReference(displayPath: outside.path)
        f.profile.source.relativeFolders = ["."]
        let events = await f.importFiles()
        XCTAssertEqual(events.map(\.status), [.failed])
        XCTAssertThrowsError(try FolderReference(displayPath: "../relative").resolvedURL())
    }

    func testNestedSourceDirectoryCannotEscapeThroughASymlink() async throws {
        let f = try ImportFixture()
        let sibling = f.root.appendingPathComponent("Unrelated")
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        try Data([9]).write(to: sibling.appendingPathComponent("other.MP4"))
        try FileManager.default.createSymbolicLink(at: f.source.appendingPathComponent("Extra"),
                                                   withDestinationURL: sibling)
        try FileManager.default.createSymbolicLink(at: f.source.appendingPathComponent("clip.MP4"),
                                                   withDestinationURL: sibling.appendingPathComponent("other.MP4"))
        let none = await f.importFiles()
        XCTAssertTrue(none.isEmpty)
        f.profile.source.relativeFolders = ["DJI_001/Extra"]
        let events = await f.importFiles()
        XCTAssertEqual(events.map(\.status), [.failed])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: f.share.path).isEmpty)
    }

    func testReplacedSourceAndLateConflictsNeverPublishPartialOrDeleteOriginal() async throws {
        for replaceSource in [true, false] {
            let f = try ImportFixture()
            let file = try f.clip()
            let destination = f.share.appendingPathComponent("clip.MP4")
            let replacement = replaceSource ? file : destination
            f.profile.transferMode = .directOnly
            f.profile.deleteSourceAfterVerifiedImport = true
            let events = await f.engine.processVolume(f.volume, configuration: f.configuration) { sample in
                if sample.completedBytes == 0 { try? Data("late".utf8).write(to: replacement, options: .atomic) }
            }
            XCTAssertEqual(events.map(\.status), [.failed])
            XCTAssertEqual(try Data(contentsOf: replacement), Data("late".utf8))
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
            let files = try FileManager.default.contentsOfDirectory(atPath: f.share.path)
            XCTAssertEqual(files, replaceSource ? [] : ["clip.MP4"])
        }
    }

    func testDeleteWaitsForAllRulesAndRequiresConsentFromEach() async throws {
        for canDelete in [false, true] {
            let f = try ImportFixture()
            let original = try f.clip()
            f.profile.verification = .none
            f.profile.deleteSourceAfterVerifiedImport = true
            var second = f.profile
            second.id = UUID()
            second.folderTemplate = "Second"
            second.deleteSourceAfterVerifiedImport = canDelete
            f.configuration.profiles.append(second)
            let events = await f.importFiles()
            XCTAssertEqual(events.map(\.status), [.imported, .imported])
            XCTAssertEqual(FileManager.default.fileExists(atPath: original.path), !canDelete)
            XCTAssertEqual(try Data(contentsOf: f.share.appendingPathComponent("Second/clip.MP4")),
                           Data("clip".utf8))
        }
    }

    func testSameCameraCannotBeItsOwnBackup() async throws {
        let f = try ImportFixture()
        let original = try f.clip()
        f.profile.deleteSourceAfterVerifiedImport = true
        f.profile.destination = FolderReference(displayPath: f.camera.path)
        f.configuration.stagingFolder = FolderReference(displayPath: f.camera.path)
        for mode in TransferMode.allCases {
            f.profile.transferMode = mode
            let result = await f.importFiles()
            XCTAssertEqual(result.map(\.status), [.failed])
            XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
        }
    }

    func testZeroByteFileAndValidAlternativeSourceFolder() async throws {
        let f = try ImportFixture()
        f.profile.source.relativeFolders = ["Missing", "DJI_001"]
        try f.clip(data: Data())
        let progress = Recorder<TransferProgress>()
        let result = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                                  progress: { progress.add($0) })
        XCTAssertEqual(result.map(\.status), [.imported])
        XCTAssertEqual(progress.values.map(\.completedBytes), [0])
        XCTAssertTrue(try Data(contentsOf: f.share.appendingPathComponent("clip.MP4")).isEmpty)
    }

    func testFinderLookupOnlyAcceptsExistingFilesInsideTheSelection() throws {
        let f = try ImportFixture()
        let file = try f.clip()
        let ref = f.profile.source.authorizationFolder
        let result = try ref.existingFileURL(relativePath: "DJI_001/clip.MP4")
        XCTAssertEqual(result.standardizedFileURL.path, file.standardizedFileURL.path)
        try FileManager.default.createSymbolicLink(at: f.source.appendingPathComponent("Shortcut"), withDestinationURL: file)
        for path in ["DJI_001/Shortcut", "DJI_001", "../clip.MP4", "Missing/clip.MP4", ""] {
            XCTAssertThrowsError(try ref.existingFileURL(relativePath: path))
        }
    }
}
