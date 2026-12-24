import XCTest
@testable import NanoIngestCore

final class InterruptionTests: XCTestCase {
    func testInterruptedWriteAndReadBackLeaveOriginalAndExistingTargetAlone() async throws {
        for duringReadBack in [false, true] {
            let f = try ImportFixture()
            f.profile.conflictPolicy = .replace
            f.profile.deleteSourceAfterVerifiedImport = true
            let source = try f.clip(data: Data(repeating: 17, count: 5 * 1024 * 1024 + 3))
            let existing = f.share.appendingPathComponent("clip.MP4")
            try Data("previous".utf8).write(to: existing)
            let settings = f.configuration
            let interrupted = Task { [engine = f.engine, volume = f.volume] in
                await engine.processVolume(volume, configuration: settings) { progress in
                    if duringReadBack == (progress.readBackBytes != nil) {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
            }
            let result = await interrupted.value
            XCTAssertTrue(interrupted.isCancelled)
            XCTAssertEqual(result.map(\.status), [.failed])
            XCTAssertEqual(try Data(contentsOf: existing), Data("previous".utf8))
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: f.share.path), ["clip.MP4"])
            XCTAssertFalse(FileManager.default.fileExists(atPath: f.queue.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
            let records = await f.database.ledgerSnapshot()
            XCTAssertTrue(records.isEmpty)
            f.profile.deleteSourceAfterVerifiedImport = false
            let retry = await f.importFiles()
            XCTAssertEqual(retry.map(\.status), [.imported])
            XCTAssertEqual(try Data(contentsOf: source), try Data(contentsOf: existing))
        }
    }

    func testInterruptedQueueReadBackSurvivesRestartWithoutCamera() async throws {
        let f = try ImportFixture(online: false)
        try f.clip(data: Data(repeating: 43, count: 5 * 1024 * 1024 + 7))
        _ = await f.importFiles()
        let snapshot = await f.database.ledgerSnapshot()
        let record = try XCTUnwrap(snapshot.first)
        let local = f.queue.appendingPathComponent(record.stagedRelativePath)
        try FileManager.default.removeItem(at: f.camera)
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let settings = f.configuration
        let interrupted = Task { [engine = f.engine] in
            await engine.flushStaging(configuration: settings) { progress in
                if progress.readBackBytes == progress.totalBytes { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let failed = await interrupted.value
        XCTAssertTrue(interrupted.isCancelled)
        XCTAssertEqual(failed.map(\.status), [.failed])
        XCTAssertTrue(FileManager.default.fileExists(atPath: local.path))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: f.share.path).isEmpty)
        let reopened = ImportDatabase(baseURL: f.store)
        let pending = await reopened.ledgerSnapshot()
        XCTAssertEqual(pending.map(\.id), [record.id])
        XCTAssertEqual(pending.map(\.status), [.staged])
        let complete = await TransferEngine(database: reopened).flushStaging(configuration: settings, progress: { _ in })
        XCTAssertEqual(complete.map(\.status), [.imported])
        let final = await reopened.ledgerSnapshot()
        XCTAssertEqual(final.map(\.contentSHA256), [record.contentSHA256])
        XCTAssertEqual(final.map(\.copyCheck), [.sha256])
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.path))
    }
}
