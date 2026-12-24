import XCTest
import NanoIngestCore
@testable import NanoIngestApp

final class TransferStatisticsTests: XCTestCase {
    private func update(_ amount: Int64, checking: Bool = false, name: String = "test.mov",
                        queued: Bool = false) -> TransferProgress {
        TransferProgress(profileName: "Camera", filename: name, completedBytes: checking ? 500 : amount,
                         totalBytes: 500, writingToQueue: queued, readBackBytes: checking ? amount : nil)
    }

    func testWriteAndReadbackAreSeparateMonotonicCounters() {
        var stats = TransferStatistics()
        stats.begin(profileID: UUID(), resuming: false)
        stats.observe(update(0), uptime: 10)
        stats.observe(update(500), uptime: 11)
        stats.observe(update(0, checking: true), uptime: 11)
        XCTAssertNil(stats.rate.current)
        stats.observe(update(250, checking: true), uptime: 12)
        XCTAssertEqual(stats.rate.series.map(\.bytesPerSecond), [250])
        XCTAssertEqual(stats.rate.samples.map(\.bytesPerSecond), [500, 250])
        XCTAssertEqual(stats.copies, 0)
        XCTAssertEqual(stats.verified, 0)
        XCTAssertEqual(stats.bytes, 0)
    }

    func testChartDoesNotConnectTwoWritesAcrossVerificationOrAnotherFile() {
        var rate = TransferRate()
        rate.observe(update(0), uptime: 0)
        rate.observe(update(500), uptime: 1)
        rate.observe(update(0, checking: true), uptime: 1)
        rate.observe(update(500, checking: true), uptime: 2)
        rate.endFile()
        rate.observe(update(0), uptime: 2)
        XCTAssertNil(rate.current)
        XCTAssertTrue(rate.series.isEmpty)
        rate.observe(update(300), uptime: 3)
        XCTAssertEqual(rate.series.map(\.bytesPerSecond), [300])
        XCTAssertEqual(rate.samples.count, 3)
        rate.observe(update(0, name: "next.mov"), uptime: 3)
        XCTAssertTrue(rate.series.isEmpty)
    }

    func testRateResetsBetweenRoutesAndRetainsAtMostThirtySeconds() {
        var rate = TransferRate()
        rate.observe(update(0), uptime: 0)
        rate.observe(update(250), uptime: 1)
        rate.observe(update(0, queued: true), uptime: 1)
        rate.observe(update(400, queued: true), uptime: 2)
        XCTAssertEqual(rate.current, 400)
        for i in 3...80 {
            rate.observe(update(0, name: "\(i).mov"), uptime: Double(i - 1))
            rate.observe(update(500, name: "\(i).mov"), uptime: Double(i))
        }
        XCTAssertEqual(rate.samples.first?.uptime, 50)
        XCTAssertEqual(rate.current, 500)
    }

    func testOnlyDurableCopiesCountTowardsVerifiedBytes() {
        var stats = TransferStatistics()
        let profile = UUID()
        stats.begin(profileID: profile, resuming: true)
        var receipt = ImportLedgerRecord(quickKey: "A", profileID: profile, sourceRelativePath: "A",
            sourceByteCount: 500, sourceModifiedAt: Date(), contentSHA256: "", copyCheck: .sha256,
            destinationIdentity: "Clips", destinationRelativePath: "A", status: .imported)
        stats.stored(receipt)
        receipt.status = .staged
        receipt.copyCheck = .size
        stats.stored(receipt)
        receipt.copyCheck = .unchecked
        stats.stored(receipt)
        receipt.status = .skipped
        receipt.copyCheck = .identical
        stats.stored(receipt)
        XCTAssertEqual(stats.copies, 3)
        XCTAssertEqual(stats.bytes, 1500)
        XCTAssertEqual(stats.verified, 1)
        XCTAssertEqual(stats.sizeChecked, 1)
        XCTAssertEqual(stats.unchecked, 1)
        XCTAssertEqual(stats.skipped, 1)
        XCTAssertEqual(stats.matched, 1)
        XCTAssertTrue(stats.resuming)
    }

    func testLateSampleWithinAnIntervalCannotRollBackOrInflateSpeed() {
        var rate = TransferRate()
        rate.observe(update(0), uptime: 10)
        rate.observe(update(120), uptime: 10.3)
        let stream = rate.stream
        rate.observe(update(45), uptime: 10.1)
        XCTAssertEqual(rate.lastProgress?.completedBytes, 120)
        XCTAssertEqual(rate.stream, stream)
        rate.observe(update(250), uptime: 10.5)
        XCTAssertEqual(rate.current, 500)
    }
}
