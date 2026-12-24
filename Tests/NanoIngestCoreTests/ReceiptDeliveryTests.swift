import XCTest
@testable import NanoIngestCore

final class ReceiptDeliveryTests: XCTestCase {
    func testEachReceiptMatchesTheDurableRecordOnBothLegs() async throws {
        let f = try ImportFixture(online: false)
        try f.clip("a.mp4")
        try f.clip("b.mov")
        let staged = Recorder<ImportLedgerRecord>()
        _ = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                         onRecordStored: { staged.add($0) }, progress: { _ in })
        let pending = await f.database.ledgerSnapshot()
        XCTAssertEqual(staged.values, pending)
        XCTAssertEqual(staged.values.map(\.status), [.staged, .staged])
        try FileManager.default.createDirectory(at: f.share, withIntermediateDirectories: true)
        let completed = Recorder<ImportLedgerRecord>()
        _ = await f.engine.flushStaging(configuration: f.configuration,
                                        onRecordStored: { completed.add($0) }, progress: { _ in })
        let finished = await f.database.ledgerSnapshot()
        XCTAssertEqual(completed.values, finished)
        XCTAssertEqual(completed.values.map(\.status), [.imported, .imported])
        XCTAssertEqual(staged.values.map(\.id), completed.values.map(\.id))
    }

    func testNoReceiptForAFailedOrPreviouslyRecordedFile() async throws {
        let f = try ImportFixture(online: false)
        try f.clip()
        let receipts = Recorder<ImportLedgerRecord>()
        f.profile.transferMode = .directOnly
        let result = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                                  onRecordStored: { receipts.add($0) }, progress: { _ in })
        XCTAssertEqual(result.map(\.status), [.failed])
        XCTAssertTrue(receipts.values.isEmpty)
        f.profile.transferMode = .directWithStaging
        _ = await f.importFiles()
        _ = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                         onRecordStored: { receipts.add($0) }, progress: { _ in })
        XCTAssertTrue(receipts.values.isEmpty)
    }
}
