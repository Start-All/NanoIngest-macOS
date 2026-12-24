import XCTest
@testable import NanoIngestCore

final class QueueIntegrityTests: XCTestCase {
    func testPendingDeliveryCannotBeRedirectedByRestoringADifferentDestination() async throws {
        let f = try ImportFixture(online: false)
        try f.clip()
        let staged = await f.importFiles()
        let copy = URL(fileURLWithPath: try XCTUnwrap(staged.first?.destinationPath))
        let original = f.configuration
        let other = f.root.appendingPathComponent("OtherShare")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        f.profile.destination = FolderReference(displayPath: other.path)
        let queued = await f.database.ledgerSnapshot()
        XCTAssertThrowsError(try f.configuration.validateQueue(queued, previousFolder: original.stagingFolder))
        let unexpected = await f.resume()
        XCTAssertEqual(unexpected.map(\.status), [.failed])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: other.path).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        f.configuration = original
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let restored = await f.resume()
        XCTAssertEqual(restored.map(\.status), [.imported])
        XCTAssertEqual(try Data(contentsOf: f.share.appendingPathComponent("clip.MP4")), Data("clip".utf8))
    }

    func testQueueAllowsBookmarkRenewalAndUnrelatedEditsButRequiresTheSameFolders() throws {
        let f = try ImportFixture()
        let record = f.record("clip.MP4", status: .staged)
        let previous = f.configuration.stagingFolder
        let other = IngestProfile()
        f.configuration.profiles.append(other)
        f.configuration.stagingFolder.bookmarkData = Data([1])
        f.profile.destination.bookmarkData = Data([2])
        XCTAssertNoThrow(try f.configuration.validateQueue([record], previousFolder: previous))
        f.configuration.stagingFolder.displayPath = f.root.appendingPathComponent("OtherQueue").path
        XCTAssertThrowsError(try f.configuration.validateQueue([record], previousFolder: previous))
        XCTAssertNoThrow(try f.configuration.validateQueue([f.record("done.MP4")], previousFolder: previous))
        f.configuration.profiles = [other]
        XCTAssertThrowsError(try f.configuration.validateQueue([record], previousFolder: nil))
    }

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

    func testMissingSourceDigestKeepsOnlyThatDeliveryPendingAfterRestart() async throws {
        let f = try ImportFixture(online: false)
        f.profile.conflictPolicy = .replace
        try f.clip("A.mov")
        try f.clip("B.mov")
        _ = await f.importFiles()
        let staged = await f.database.ledgerSnapshot()
        var incomplete = try XCTUnwrap(staged.first { $0.destinationRelativePath == "A.mov" })
        incomplete.contentSHA256 = ""
        try await f.database.upsert(incomplete)
        let local = f.queue.appendingPathComponent(incomplete.stagedRelativePath)
        try Data("edit".utf8).write(to: local)
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let target = f.share.appendingPathComponent("A.mov")
        try Data("safe".utf8).write(to: target)

        let database = ImportDatabase(baseURL: f.store)
        let result = await TransferEngine(database: database)
            .flushStaging(configuration: f.configuration, progress: { _ in })
        XCTAssertEqual(result.map(\.status), [.failed, .imported])
        XCTAssertEqual(result.first?.sourcePath, local.path)
        XCTAssertEqual(try Data(contentsOf: target), Data("safe".utf8))
        XCTAssertEqual(try Data(contentsOf: local), Data("edit".utf8))
        XCTAssertEqual(try Data(contentsOf: f.share.appendingPathComponent("B.mov")), Data("clip".utf8))
        let remaining = await ImportDatabase(baseURL: f.store).stagedRecords(profileID: f.profile.id)
        XCTAssertEqual(remaining.map(\.id), [incomplete.id])
        XCTAssertEqual(remaining.first?.contentSHA256, "")
    }

    func testNameOnlySkipCanBeRetriedThroughTheQueueWithACapturedDigest() async throws {
        let f = try ImportFixture()
        f.profile.conflictPolicy = .skip
        f.profile.verification = .none
        try f.clip()
        let target = f.share.appendingPathComponent("clip.MP4")
        try Data("safe".utf8).write(to: target)
        _ = await f.importFiles()
        let initial = await f.database.ledgerSnapshot()
        let skipped = try XCTUnwrap(initial.first)
        XCTAssertEqual(skipped.copyCheck, .nameOnly)
        XCTAssertTrue(skipped.contentSHA256.isEmpty)

        try await f.database.requestRetry(recordIDs: [skipped.id])
        f.profile.transferMode = .alwaysStage
        _ = await f.importFiles()
        let staged = await f.database.stagedRecords(profileID: f.profile.id)
        XCTAssertEqual(staged.first?.contentSHA256.count, 64)
        let database = ImportDatabase(baseURL: f.store)
        let result = await TransferEngine(database: database)
            .flushStaging(configuration: f.configuration, progress: { _ in })
        XCTAssertEqual(result.map(\.status), [.imported])
        XCTAssertEqual(try Data(contentsOf: target), Data("clip".utf8))
        let history = await database.ledgerSnapshot()
        XCTAssertEqual(history.map(\.id), [skipped.id])
        XCTAssertEqual(history.first?.copyCheck, .sha256)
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
        XCTAssertEqual(Set(resumed.map(\.sourcePath)), [f.queue.path, f.queue.appendingPathComponent("staged.MP4").path])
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
