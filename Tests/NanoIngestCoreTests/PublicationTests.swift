import XCTest
@testable import NanoIngestCore

/// Simulate another writer using only temporary test folders. File lengths are
/// kept equal so a size check alone cannot detect the replacement.
final class PublicationTests: XCTestCase {
    func testTargetReplacedAfterLedgerWriteNeverAuthorizesCameraDeletion() async throws {
        let f = try ImportFixture()
        let file = try f.clip()
        f.profile.deleteSourceAfterVerifiedImport = true
        let target = f.share.appendingPathComponent("clip.MP4")
        let result = await f.engine.processVolume(f.volume, configuration: f.configuration,
            onRecordStored: { _ in try? Data("late".utf8).write(to: target, options: .atomic) },
            progress: { _ in })
        XCTAssertEqual(try Data(contentsOf: target), Data("late".utf8))
        XCTAssertEqual(result.first?.sourceRemoval, .failed)
        XCTAssertEqual(try Data(contentsOf: file), Data("clip".utf8))
    }

    func testTargetReplacedDuringResumeKeepsQueueEntryAndLocalFile() async throws {
        let f = try ImportFixture(online: false)
        try f.clip()
        _ = await f.importFiles()
        let records = await ImportDatabase(baseURL: f.store).ledgerSnapshot()
        let staged = try XCTUnwrap(records.first)
        let local = f.queue.appendingPathComponent(staged.stagedRelativePath)
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let target = f.share.appendingPathComponent("clip.MP4")
        // A competing writer replaces the copy while the initial ledger commit
        // is in flight. A second commit restores the original queue entry.
        let database = ImportDatabase(baseURL: f.store) { bytes, url in
            try PrivateFileStore.replace(bytes, at: url)
            if try Data(contentsOf: target) == Data("clip".utf8) {
                try Data("late".utf8).write(to: target, options: .atomic)
            }
        }
        let receipts = Recorder<ImportLedgerRecord>()
        let result = await TransferEngine(database: database).flushStaging(configuration: f.configuration,
            onRecordStored: { receipts.add($0) }, progress: { _ in })
        XCTAssertEqual(result.map(\.status), [.failed])
        XCTAssertTrue(receipts.values.isEmpty)
        let current = await database.ledgerSnapshot()
        XCTAssertEqual(current, [staged])
        let reopened = ImportDatabase(baseURL: f.store)
        let pending = await reopened.ledgerSnapshot()
        XCTAssertEqual(pending, [staged])
        XCTAssertEqual(try Data(contentsOf: local), Data("clip".utf8))

        let recovered = await TransferEngine(database: reopened).flushStaging(configuration: f.configuration,
            onRecordStored: { receipts.add($0) }, progress: { _ in })
        XCTAssertEqual(recovered.map(\.status), [.imported])
        XCTAssertEqual(receipts.values.map(\.id), [staged.id])
        XCTAssertEqual(try Data(contentsOf: target), Data("late".utf8))
        XCTAssertEqual(try Data(contentsOf: f.share.appendingPathComponent("clip_2.MP4")), Data("clip".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.path))
    }

    func testReplacingAnExistingFileRejectsAnInterveningWriter() async throws {
        let f = try ImportFixture()
        let file = try f.clip()
        f.profile.conflictPolicy = .replace
        f.profile.deleteSourceAfterVerifiedImport = true
        let target = f.share.appendingPathComponent("clip.MP4")
        try Data("past".utf8).write(to: target)
        let result = await f.engine.processVolume(f.volume, configuration: f.configuration) { sample in
            if sample.completedBytes == 0 { try? Data("late".utf8).write(to: target, options: .atomic) }
        }
        XCTAssertEqual(result.map(\.status), [.failed])
        XCTAssertEqual(try Data(contentsOf: target), Data("late".utf8))
        XCTAssertEqual(try Data(contentsOf: file), Data("clip".utf8))
    }

    func testSwappedPartialIsNeitherPublishedNorUnlinked() async throws {
        let f = try ImportFixture()
        let file = try f.clip()
        f.profile.deleteSourceAfterVerifiedImport = true
        let folder = f.share
        let result = await f.engine.processVolume(f.volume, configuration: f.configuration) { sample in
            guard sample.readBackBytes == sample.totalBytes,
                  let items = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil),
                  let temporary = items.first(where: { $0.pathExtension == "partial" }) else { return }
            try? Data("late".utf8).write(to: temporary, options: .atomic)
        }
        XCTAssertEqual(result.map(\.status), [.failed])
        XCTAssertEqual(try Data(contentsOf: file), Data("clip".utf8))
        let items = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(items.map(\.pathExtension), ["partial"])
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(items.first)), Data("late".utf8))
    }
}
