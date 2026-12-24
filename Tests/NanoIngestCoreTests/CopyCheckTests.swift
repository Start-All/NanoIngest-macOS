import XCTest
@testable import NanoIngestCore

final class CopyCheckTests: XCTestCase {
    func testReadBackIsIndependentOfTheSourceDigestAndCurrentSettings() async throws {
        let settings: [(VerificationMode, CopyCheck)] = [(.none, .unchecked), (.size, .size), (.sha256, .sha256)]
        for (mode, check) in settings {
            let f = try ImportFixture()
            try f.clip()
            f.profile.verification = mode
            let progress = Recorder<TransferProgress>()
            _ = await f.engine.processVolume(f.volume, configuration: f.configuration, progress: { progress.add($0) })
            f.profile.verification = .sha256
            let afterRestart = await ImportDatabase(baseURL: f.store).ledgerSnapshot()
            let record = try XCTUnwrap(afterRestart.first)
            XCTAssertEqual(record.contentSHA256.count, 64)
            XCTAssertEqual(record.copyCheck, check)
            XCTAssertEqual(progress.values.compactMap(\.readBackBytes), mode == .sha256 ? [0, 4] : [])
        }
    }

    func testQueuedAndFinalChecksAreSeparate() async throws {
        let f = try ImportFixture(online: false)
        try f.clip()
        f.profile.verification = .size
        _ = await f.importFiles()
        let staged = await f.database.ledgerSnapshot()
        XCTAssertEqual(staged.first?.copyCheck, .size)
        f.profile.verification = .sha256
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        _ = await f.resume()
        let final = await f.database.ledgerSnapshot()
        XCTAssertEqual(final.first?.copyCheck, .sha256)
        XCTAssertEqual(final.first?.status, .imported)
    }

    func testOldRecordsDoNotAcquireVerificationByInference() throws {
        let f = try ImportFixture()
        var record = f.record("clip.MP4")
        record.contentSHA256 = String(repeating: "f", count: 64)
        let data = try JSONEncoder().encode(record)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("copyCheck"))
        let decoded = try JSONDecoder().decode(ImportLedgerRecord.self, from: data)
        XCTAssertNil(decoded.copyCheck)
    }

    func testDistinguishesNameConflictFromConfirmedMatch() async throws {
        for policy in [ConflictPolicy.rename, .skip] {
            let f = try ImportFixture()
            try f.clip()
            f.profile.conflictPolicy = policy
            try Data("clip".utf8).write(to: f.share.appendingPathComponent("clip.MP4"))
            _ = await f.importFiles()
            let existing = await f.database.ledgerSnapshot()
            XCTAssertEqual(existing.first?.status, .skipped)
            XCTAssertEqual(existing.first?.copyCheck, policy == .skip ? .nameOnly : .identical)
        }
    }

    func testForcedReadBackBeforeRemovingSourceIsRecorded() async throws {
        let f = try ImportFixture()
        try f.clip()
        f.profile.verification = .none
        f.profile.deleteSourceAfterVerifiedImport = true
        let events = await f.importFiles()
        XCTAssertEqual(events.compactMap(\.sourceRemoval), [.removed])
        let records = await f.database.ledgerSnapshot()
        XCTAssertEqual(records.first?.copyCheck, .sha256)
    }
}
