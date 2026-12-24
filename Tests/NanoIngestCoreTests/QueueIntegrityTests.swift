import XCTest
@testable import NanoIngestCore

final class QueueIntegrityTests: XCTestCase {
    func testQueueRetainsTamperedFileAndNeverOverwritesDestination() async throws {
        let f = try ImportFixture(online: false)
        f.profile.conflictPolicy = .replace
        try f.clip()
        let first = await f.importFiles()
        let queuePath = try XCTUnwrap(first.first?.destinationPath)
        try Data("edit".utf8).write(to: URL(fileURLWithPath: queuePath))
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let target = f.share.appendingPathComponent("clip.MP4")
        try Data("safe".utf8).write(to: target)
        let resumed = await f.resume()
        XCTAssertEqual(resumed.map(\.status), [.failed])
        XCTAssertEqual(try Data(contentsOf: target), Data("safe".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: queuePath))
        let snapshot = await f.database.ledgerSnapshot()
        XCTAssertEqual(snapshot.map(\.status), [.staged])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: f.share.path), ["clip.MP4"])
    }

    func testQueuedCollisionsDoNotShareOneStagedFile() async throws {
        for policy in ConflictPolicy.allCases {
            let f = try ImportFixture(online: false)
            f.profile.conflictPolicy = policy
            f.profile.filenameTemplate = "common.mp4"
            try f.clip("A.MP4", data: Data([1]))
            try f.clip("B.MP4", data: Data([2]))
            let queued = await f.importFiles()
            XCTAssertEqual(queued.map(\.status), [.staged, .staged])
            XCTAssertEqual(Set(queued.map(\.destinationPath)).count, 2)
            try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
            let resumed = await f.resume()
            XCTAssertEqual(resumed.map(\.status), [.imported, policy == .skip ? .skipped : .imported])
            let first = try Data(contentsOf: f.share.appendingPathComponent("common.mp4"))
            XCTAssertEqual(first, Data([policy == .replace ? 2 : 1]))
            if policy == .rename {
                XCTAssertEqual(try Data(contentsOf: f.share.appendingPathComponent("common_2.mp4")), Data([2]))
            }
        }
    }

    func testSkipByNameKeepsAConflictingLocalCopy() async throws {
        let f = try ImportFixture(online: false)
        f.profile.conflictPolicy = .skip
        try f.clip()
        let queued = await f.importFiles()
        let file = URL(fileURLWithPath: try XCTUnwrap(queued.first?.destinationPath))
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let target = f.share.appendingPathComponent("clip.MP4")
        try Data("keep".utf8).write(to: target)
        let resumed = await f.resume()
        XCTAssertEqual(resumed.map(\.status), [.skipped])
        XCTAssertEqual(try Data(contentsOf: file), Data("clip".utf8))
        XCTAssertEqual(try Data(contentsOf: target), Data("keep".utf8))
        let history = await f.database.ledgerSnapshot()
        XCTAssertFalse(try XCTUnwrap(history.first?.stagedRelativePath).isEmpty)
    }

    func testLegacyQueueLayoutAndCapturedDigestSurviveARestart() async throws {
        let f = try ImportFixture()
        let parent = f.queue.appendingPathComponent(f.profile.id.uuidString)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let file = parent.appendingPathComponent("A.mov")
        try Data("clip".utf8).write(to: file)
        var row = f.record("A.mov", status: .staged)
        row.stagedRelativePath = "\(f.profile.id.uuidString)/A.mov"
        try await f.database.upsert(row)
        let database = ImportDatabase(baseURL: f.store)
        let engine = TransferEngine(database: database)
        let result = await engine.flushStaging(configuration: f.configuration, progress: { _ in })
        XCTAssertEqual(result.map(\.status), [.imported])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let history = await database.ledgerSnapshot()
        XCTAssertEqual(history.first?.id, row.id)
        XCTAssertEqual(history.first?.contentSHA256.count, 64)
        XCTAssertEqual(history.first?.stagedRelativePath, "")
    }

    func testQueuePathsCannotReadOrWriteOutsideRoots() async throws {
        let f = try ImportFixture()
        let file = try f.clip()
        try FileManager.default.createDirectory(at: f.queue, withIntermediateDirectories: true)
        try Data("clip".utf8).write(to: f.queue.appendingPathComponent("staged.MP4"))
        var readEscape = f.record("read", status: .staged)
        readEscape.stagedRelativePath = "../Camera/DCIM/DJI_001/clip.MP4"
        var writeEscape = f.record("write", status: .staged)
        writeEscape.stagedRelativePath = "staged.MP4"
        writeEscape.destinationRelativePath = "../unrelated.MP4"
        try await f.database.upsert(readEscape)
        try await f.database.upsert(writeEscape)
        let resumed = await f.resume()
        XCTAssertEqual(resumed.map(\.status), [.failed, .failed])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: f.share.path).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.root.appendingPathComponent("unrelated.MP4").path))
    }

    func testLedgerFailureDoesNotTriggerFallbackOrSourceDeletion() async throws {
        for online in [true, false] {
            let f = try ImportFixture(online: online)
            let source = try f.clip()
            f.profile.deleteSourceAfterVerifiedImport = true
            _ = await f.database.ledgerSnapshot()
            try FileManager.default.createDirectory(at: f.store.appendingPathComponent("ledger.json"),
                                                    withIntermediateDirectories: true)
            let events = await f.importFiles()
            XCTAssertEqual(events.map(\.status), [.failed])
            XCTAssertEqual(try Data(contentsOf: source), Data("clip".utf8))
            let contents = try? FileManager.default.contentsOfDirectory(atPath: f.queue.path)
            XCTAssertTrue(contents?.isEmpty ?? true)
            let history = await f.database.ledgerSnapshot()
            XCTAssertTrue(history.isEmpty)
        }
    }

    func testProgressIdentifiesTheActualRouteAndRule() async throws {
        let f = try ImportFixture(online: false)
        try f.clip()
        f.profile.folderTemplate = "{yyyy}/{yyyy-MM-dd}"
        let samples = Recorder<TransferProgress>()
        _ = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                         progress: { samples.add($0) })
        XCTAssertEqual(samples.values.map(\.writingToQueue), [true, true, true, true])
        XCTAssertTrue(samples.values.allSatisfy { $0.profileID == f.profile.id })
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        _ = await f.engine.flushStaging(configuration: f.configuration, progress: { samples.add($0) })
        XCTAssertEqual(samples.values.map(\.writingToQueue), [true, true, true, true, false, false, false, false])
        XCTAssertEqual(Set(samples.values.map(\.destinationSubfolder)), ["2026/2026-01-01"])
    }
}
