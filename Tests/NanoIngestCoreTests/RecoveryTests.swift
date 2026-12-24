import XCTest
@testable import NanoIngestCore

final class RecoveryTests: XCTestCase {
    func testFailedLedgerWriteDoesNotChangeDedupOrQueueCounts() async throws {
        let f = try ImportFixture()
        let first = f.record("first")
        try await f.database.upsert(first)
        let file = f.store.appendingPathComponent("ledger.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        do {
            try await f.database.upsert(f.record("second", status: .staged))
            XCTFail("Write into a directory succeeded")
        } catch {}
        do {
            _ = try await f.database.requestRetry(recordIDs: [first.id])
            XCTFail("A retry was committed without durable storage")
        } catch {}
        let snapshot = await f.database.ledgerSnapshot()
        let bytes = await f.database.stagedByteCount()
        let lookup = await f.database.record(forQuickKey: "second")
        XCTAssertEqual(snapshot, [first])
        XCTAssertNil(lookup)
        XCTAssertEqual(bytes, 0)
    }

    func testUnreadableLedgerIsNotTreatedAsEmptyOrOverwritten() async throws {
        let f = try ImportFixture()
        let source = try f.clip()
        f.profile.deleteSourceAfterVerifiedImport = true
        try FileManager.default.createDirectory(at: f.store, withIntermediateDirectories: true)
        let path = f.store.appendingPathComponent("ledger.json")
        let corrupt = Data("[{".utf8)
        try corrupt.write(to: path)
        let db = ImportDatabase(baseURL: f.store)
        let events = await TransferEngine(database: db)
            .processVolume(f.volume, configuration: f.configuration, progress: { _ in })
        XCTAssertEqual(events.map(\.status), [.failed])
        XCTAssertEqual(try Data(contentsOf: path), corrupt)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: f.share.path).isEmpty)
    }

    func testTwoImportRequestsAndTwoFlushesDoNotRace() async throws {
        let f = try ImportFixture(online: false)
        for n in 1...6 { try f.clip("clip\(n).MP4") }
        let starts = Recorder<TransferStartContext>()
        let engine = f.engine, config = f.configuration, volume = f.volume
        let staged = await withTaskGroup(of: [TransferEvent].self) { tasks in
            for _ in 0..<4 {
                tasks.addTask {
                    await engine.processVolume(volume, configuration: config, progress: { _ in },
                                               onTransferStarted: { starts.add($0) })
                }
            }
            var all = [TransferEvent]()
            for await events in tasks { all += events }
            return all
        }
        XCTAssertEqual(staged.count, 6)
        XCTAssertEqual(starts.values.count, 1)
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        async let first = engine.flushStaging(configuration: config, progress: { _ in })
        async let second = engine.flushStaging(configuration: config, progress: { _ in })
        let events = await first + second
        XCTAssertEqual(events.count, 6)
        XCTAssertTrue(events.allSatisfy { $0.status == .imported })
    }

    func testLimitAndMissingQueueItemDoNotClearLedger() async throws {
        let f = try ImportFixture(online: false)
        f.configuration.stagingLimitGB = 1
        try await f.database.upsert(f.record("retained", status: .staged, bytes: 999_999_999))
        try f.clip()
        let rejected = await f.importFiles()
        XCTAssertEqual(rejected.map(\.status), [.failed])
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.queue.path))
        try FileManager.default.createDirectory(at: f.queue, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let events = await f.resume()
        XCTAssertEqual(events.map(\.status), [.failed])
        let bytes = await f.database.stagedByteCount()
        XCTAssertEqual(bytes, 999_999_999)
    }

    func testLedgerRetryIsPersistedCancellableAndSelective() async throws {
        let f = try ImportFixture()
        let rows = [f.record("one"), f.record("two", status: .skipped), f.record("three", status: .staged)]
        for row in rows { try await f.database.upsert(row) }
        let ids = Set(rows.map(\.id))
        let a = try await f.database.requestRetry(recordIDs: ids)
        let b = try await f.database.requestRetry(recordIDs: ids)
        let disk = ImportDatabase(baseURL: f.store)
        let c = try await disk.cancelRetry(recordIDs: ids)
        let d = try await disk.cancelRetry(recordIDs: ids)
        XCTAssertEqual([a, b, c, d], [2, 0, 2, 0])
        let selected = try await disk.removeRecords(recordIDs: [rows[1].id])
        let result = await ImportDatabase(baseURL: f.store).ledgerSnapshot()
        XCTAssertEqual(selected, 1)
        XCTAssertEqual(Set(result.map(\.id)), [rows[0].id, rows[2].id])
    }

    func testResetLeavesUnrelatedFilesInTheDatabaseFolderAlone() async throws {
        let f = try ImportFixture()
        try await f.database.upsert(f.record("clip.MP4"))
        let other = f.store.appendingPathComponent("history.json")
        let preserved = Data("separate history".utf8)
        try preserved.write(to: other)

        try await f.database.reset()
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.store.appendingPathComponent("ledger.json").path))
        XCTAssertEqual(try Data(contentsOf: other), preserved)
    }

    func testResetCannotDeleteDirectoryOrMediaAtLedgerPath() async throws {
        let f = try ImportFixture()
        let folder = f.store.appendingPathComponent("ledger.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let media = folder.appendingPathComponent("clip.mp4")
        try Data([1]).write(to: media)
        do {
            try await f.database.reset()
            XCTFail("Refuse to remove a directory in place of a ledger")
        } catch {}
        XCTAssertEqual(try Data(contentsOf: media), Data([1]))
    }

    func testIndexMaintainsBothKeysAndRefusesAmbiguousReplacement() async throws {
        let f = try ImportFixture()
        var a = f.record("a")
        let b = f.record("b", status: .staged)
        try await f.database.upsert(a)
        try await f.database.upsert(b)
        let attributes = try FileManager.default.attributesOfItem(atPath: f.store.appendingPathComponent("ledger.json").path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        a.quickKey = "b"
        do {
            try await f.database.upsert(a)
            XCTFail("Two records cannot acquire the same key")
        } catch {}
        a.quickKey = "new"
        try await f.database.upsert(a)
        let old = await f.database.record(forQuickKey: "a")
        let new = await f.database.record(forQuickKey: "new")
        let untouched = await f.database.record(forQuickKey: "b")
        XCTAssertNil(old)
        XCTAssertEqual(new, a)
        XCTAssertEqual(untouched, b)
    }
}
