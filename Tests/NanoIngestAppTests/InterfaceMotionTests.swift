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
            model.activity = .complete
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
        verified.ledgerIssue = "Offline"
        XCTAssertFalse(verified.showsVerifiedCompletion)
    }
}
