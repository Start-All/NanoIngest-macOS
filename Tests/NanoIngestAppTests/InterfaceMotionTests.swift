import XCTest
import SwiftUI
import NanoIngestCore
@testable import NanoIngestApp

final class InterfaceMotionTests: XCTestCase {
    func testMotionCanOnlyBeReducedWithinTheApp() {
        var environment = EnvironmentValues()
        let system = environment.accessibilityReduceMotion
        environment.interfaceMotion = InterfaceMotion(reduced: true)
        XCTAssertTrue(environment.interfaceMotion.reduced)
        environment.interfaceMotion = InterfaceMotion(reduced: false)
        XCTAssertEqual(environment.interfaceMotion.reduced, system)
    }

    func testReducedMotionDoesNotScheduleCustomAnimations() {
        for reduced in [false, true] {
            let policy = InterfaceMotion(reduced: reduced)
            for animation in [policy.selection, policy.layout, policy.feedback, policy.hover, policy.progress] {
                XCTAssertEqual(animation == nil, reduced)
            }
        }
    }

    @MainActor
    func testOnlyACompletedVerifiedImportCanShowTheCheckmark() {
        var rule = IngestProfile(destination: FolderReference(displayPath: "/Volumes/ExampleNAS/Clips"))
        rule.source.authorizationFolder = FolderReference(displayPath: "/Volumes/CameraDemo/DCIM")
        let settings = AppConfiguration(profiles: [rule])
        func run(_ status: TransferStatus, _ check: CopyCheck?) -> AppModel {
            var stats = TransferStatistics()
            stats.begin(profileID: rule.id, resuming: false)
            stats.stored(ImportLedgerRecord(quickKey: "one", profileID: rule.id, sourceRelativePath: "A.mov",
                sourceByteCount: 42, sourceModifiedAt: Date(), contentSHA256: "", copyCheck: check,
                destinationIdentity: rule.destination.displayPath, destinationRelativePath: "A.mov", status: status))
            stats.finish([])
            let model = AppModel(preview: settings, statistics: stats)
            model.presentImportResult()
            return model
        }

        for check in [CopyCheck.size, .unchecked, nil] {
            XCTAssertFalse(run(.imported, check).showsVerifiedCompletion)
        }
        XCTAssertFalse(run(.staged, .sha256).showsVerifiedCompletion)
        XCTAssertFalse(run(.skipped, .nameOnly).showsVerifiedCompletion)
        XCTAssertFalse(run(.skipped, .identical).showsVerifiedCompletion)
        let verified = run(.imported, .sha256)
        XCTAssertTrue(verified.showsVerifiedCompletion)
        verified.isWorking = true
        XCTAssertFalse(verified.showsVerifiedCompletion)
        verified.isWorking = false
        verified.activity = .issue
        XCTAssertFalse(verified.showsVerifiedCompletion)
        verified.activity = .complete
        verified.statusText = "Ejected"
        XCTAssertFalse(verified.showsVerifiedCompletion)
        verified.presentImportResult()
        XCTAssertTrue(verified.showsVerifiedCompletion)
        verified.ledgerIssue = "Offline"
        XCTAssertFalse(verified.showsVerifiedCompletion)
    }

    @MainActor
    func testRecordingStateUsesTheSameHeadlineInTheSidebarAndTransfer() {
        let rule = UUID()
        var stats = TransferStatistics()
        stats.begin(profileID: rule, resuming: false)
        stats.observe(TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 500,
                                       totalBytes: 500, profileID: rule), uptime: 1)
        let model = AppModel(preview: AppConfiguration(), statistics: stats)
        model.isWorking = true
        model.activity = .importing
        XCTAssertTrue(model.showsTransfer)
        XCTAssertEqual(model.menuStatus, String(localized: "正在更新导入账本"))
        model.isWorking = false
        XCTAssertFalse(model.showsTransfer)
        XCTAssertNotEqual(model.menuStatus, String(localized: "正在更新导入账本"))
    }

    func testProgressMovesForwardWithinOneStreamAndResetsAcrossBoundaries() {
        var rate = TransferRate()
        var update = TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 0,
                                      totalBytes: 500, profileID: UUID())
        var stream = rate.stream
        rate.observe(update, uptime: 1)
        update.completedBytes = 500
        rate.observe(update, uptime: 2)
        XCTAssertEqual(rate.stream, stream)
        XCTAssertEqual(rate.current, 500)
        update.readBackBytes = 0
        rate.observe(update, uptime: 3)
        XCTAssertNotEqual(rate.stream, stream)
        stream = rate.stream
        XCTAssertNil(rate.current)
        update.readBackBytes = 500
        rate.observe(update, uptime: 4)
        XCTAssertEqual(rate.stream, stream)
        update.readBackBytes = nil
        update.completedBytes = 0
        rate.observe(update, uptime: 5)
        XCTAssertNotEqual(rate.stream, stream)
        stream = rate.stream
        update.completedBytes = 300
        rate.observe(update, uptime: 6)
        update.completedBytes = 0
        rate.observe(update, uptime: 7)
        XCTAssertNotEqual(rate.stream, stream, "A same-name file can follow a copy without read-back")
        stream = rate.stream
        update.writingToQueue = true
        rate.observe(update, uptime: 8)
        XCTAssertNotEqual(rate.stream, stream)
        stream = rate.stream
        XCTAssertTrue(rate.series.isEmpty)
        update.profileID = UUID()
        rate.observe(update, uptime: 9)
        XCTAssertNotEqual(rate.stream, stream)
    }

    func testReceiptKeepsTheLastFrameButStartsANewGaugeForIdenticalSamples() {
        var stats = TransferStatistics()
        let rule = UUID()
        stats.begin(profileID: rule, resuming: false)
        let sample = TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 500,
                                      totalBytes: 500, profileID: rule)
        stats.observe(sample, uptime: 1)
        let stream = stats.rate.stream
        stats.stored(ImportLedgerRecord(quickKey: "first", profileID: rule, sourceRelativePath: "One/A.MP4",
            sourceByteCount: 500, sourceModifiedAt: Date(), contentSHA256: "", copyCheck: .size,
            destinationIdentity: "Clips", destinationRelativePath: "A.MP4", status: .imported))
        XCTAssertEqual(stats.rate.stream, stream)
        XCTAssertEqual(stats.rate.lastProgress?.completedBytes, 500)
        stats.observe(sample, uptime: 1.1)
        XCTAssertNotEqual(stats.rate.stream, stream)
        XCTAssertNil(stats.rate.current)
    }

    func testRapidPhaseAndSessionChangesCannotReuseAReading() {
        var stats = TransferStatistics()
        let rule = UUID()
        stats.begin(profileID: rule, resuming: false)
        var p = TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 0,
                                 totalBytes: 500, profileID: rule)
        stats.observe(p, uptime: 0)
        p.completedBytes = 500
        stats.observe(p, uptime: 1)
        XCTAssertEqual(stats.rate.current, 500)
        p.readBackBytes = 0
        stats.observe(p, uptime: 1.1)
        p.readBackBytes = 500
        stats.observe(p, uptime: 1.2)
        p.readBackBytes = nil
        p.filename = "B.MP4"
        p.completedBytes = 0
        stats.observe(p, uptime: 1.3)
        XCTAssertNil(stats.rate.current)
        let stream = stats.rate.stream
        stats.begin(profileID: rule, resuming: true)
        XCTAssertNotEqual(stats.rate.stream, stream)
        XCTAssertNil(stats.rate.current)
    }

    @MainActor
    func testGaugeDoesNotRoundAnIncompletePhaseUpToOneHundredPercent() {
        let sample = TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 10_000,
                                      totalBytes: 10_000)
        var gauge = TransferReadout(sample: sample) { _, _ in EmptyView() }
        for value in [0.0, 0.2, 0.67, 0.9, 0.995, 0.9999] {
            gauge.animatableData = value
            XCTAssertEqual(gauge.animatableData, value)
            XCTAssertEqual(gauge.bytes, Int64((value * 10_000).rounded()))
            XCTAssertLessThanOrEqual(TransferProgress.displayedFraction(gauge.animatableData), 0.99)
        }
        gauge.animatableData = 1
        XCTAssertEqual(gauge.bytes, sample.completedBytes)
        XCTAssertEqual(TransferProgress.displayedFraction(gauge.animatableData), 1)
    }

    @MainActor
    func testReadoutTracksReadBackAndPreservesTheLastByte() {
        var sample = TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 1_000,
                                      totalBytes: 1_000, readBackBytes: 400)
        var readout = TransferReadout(sample: sample) { _, _ in EmptyView() }
        XCTAssertEqual(readout.bytes, 400)
        readout.animatableData = 0.15
        XCTAssertEqual(readout.bytes, 150)
        sample.totalBytes = Int64.max
        sample.readBackBytes = Int64.max
        XCTAssertEqual(TransferReadout(sample: sample) { _, _ in EmptyView() }.bytes, Int64.max)
    }
}
