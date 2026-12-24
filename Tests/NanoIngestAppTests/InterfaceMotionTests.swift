import XCTest
import SwiftUI
import NanoIngestCore
@testable import NanoIngestApp

final class InterfaceMotionTests: XCTestCase {
    @MainActor
    func testInterfaceStyleIsLocalAndDefaultsToNative() throws {
        let domain = "NanoIngest.Tests." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { store.removePersistentDomain(forName: domain) }
        func selection() -> AppStorage<InterfaceStyle> {
            AppStorage(wrappedValue: InterfaceStyle.defaultValue, InterfaceStyle.storageKey, store: store)
        }
        XCTAssertEqual(EnvironmentValues().interfaceStyle, .native)
        XCTAssertEqual(selection().wrappedValue, .native)
        XCTAssertTrue(selection().wrappedValue.usesNativeStyle)
        selection().wrappedValue.usesNativeStyle = false
        XCTAssertEqual(store.string(forKey: InterfaceStyle.storageKey), "classic")
        XCTAssertEqual(selection().wrappedValue, .classic)
        XCTAssertFalse(selection().wrappedValue.usesNativeStyle)
        selection().wrappedValue.usesNativeStyle = true
        XCTAssertEqual(store.string(forKey: InterfaceStyle.storageKey), "native")
        XCTAssertEqual(selection().wrappedValue, .native)
        selection().wrappedValue = .classic
        store.removeObject(forKey: InterfaceStyle.storageKey)
        XCTAssertEqual(selection().wrappedValue, .native)
        store.set("unknown", forKey: InterfaceStyle.storageKey)
        XCTAssertEqual(selection().wrappedValue, .native)
    }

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
            for animation in [policy.selection, policy.feedback, policy.progress] {
                XCTAssertEqual(animation == nil, reduced)
            }
        }
    }

    func testProgressInterpolatesOnlyInsideTheCurrentPhase() {
        let normal = InterfaceMotion(reduced: false)
        let reduced = InterfaceMotion(reduced: true)
        XCTAssertNil(normal.progress(to: 0))
        XCTAssertNotNil(normal.progress(to: 0.99))
        XCTAssertNil(normal.progress(to: 1))
        XCTAssertNil(reduced.progress(to: 0.5))
    }

    func testOverviewColumnsFollowAvailableDetailWidth() {
        XCTAssertEqual(OverviewColumns(width: 440), .single)
        XCTAssertEqual(OverviewColumns(width: 599), .single)
        XCTAssertEqual(OverviewColumns(width: 600), .splitRoute)
        XCTAssertEqual(OverviewColumns(width: 719), .splitRoute)
        XCTAssertEqual(OverviewColumns(width: 720), .splitAll)
        XCTAssertEqual(OverviewColumns(width: 1080), .splitAll)
    }

    func testOverviewKeepsBothCardsWhenOnlyCompactTypeFits() {
        let medium = OverviewLayout(size: CGSize(width: 760, height: 692))
        let regular = OverviewLayout(size: CGSize(width: 904, height: 692))
        XCTAssertEqual(medium.columns, .splitAll)
        XCTAssertEqual(regular.columns, .splitAll)
        XCTAssertTrue(medium.compact)
        XCTAssertFalse(regular.compact)
        XCTAssertLessThan(medium.cardInset, regular.cardInset)
        XCTAssertEqual(regular.spacing, 24)
        XCTAssertEqual(regular.verticalInset, 30)
    }

    func testVerticalResizingPreservesColumnsAndTightensSpacingGradually() {
        for width: CGFloat in [399, 680, 745, 900] {
            let expected = OverviewLayout(size: CGSize(width: width, height: 744))
            var previous = OverviewLayout(size: CGSize(width: width, height: 470))
            for height in 471...900 {
                let layout = OverviewLayout(size: CGSize(width: width, height: CGFloat(height)))
                XCTAssertEqual(layout.columns, expected.columns)
                XCTAssertEqual(layout.inset, expected.inset)
                XCTAssertEqual(layout.compact, expected.compact)
                XCTAssertGreaterThanOrEqual(layout.verticalInset, previous.verticalInset)
                XCTAssertLessThanOrEqual(layout.verticalInset - previous.verticalInset, 1)
                XCTAssertGreaterThanOrEqual(layout.spacing, previous.spacing)
                XCTAssertLessThanOrEqual(layout.spacing - previous.spacing, 1)
                previous = layout
            }
        }
    }

    @MainActor
    func testConnectionAndLongScanTitlesKeepTheOverviewHeightStable() {
        checkConnectionLayout(.native)
    }

    @MainActor
    func testClassicOverviewKeepsItsHeightDuringConnectionAndScan() {
        checkConnectionLayout(.classic)
    }

    @MainActor
    private func checkConnectionLayout(_ style: InterfaceStyle) {
        var profile = IngestProfile(destination: FolderReference(displayPath: "/Volumes/ExampleNAS/Clips"))
        profile.source.authorizationFolder = FolderReference(displayPath: "/Volumes/CameraDemo/DCIM")
        let camera = VolumeDescriptor(mountURL: URL(fileURLWithPath: "/Volumes/CameraDemo"),
                                      volumeName: profile.source.volumeName, deviceVendor: "DJI",
                                      deviceModel: "Osmo Nano", deviceProtocol: "USB", isRemovable: true)
        for width: CGFloat in [371, 440, 560, 600, 615, 720, 819, 820, 850, 905] {
            let model = AppModel(preview: AppConfiguration(profiles: [profile]))
            let state = LibraryState()
            let layout = OverviewLayout(size: CGSize(width: width, height: 692))
            let content = VStack(spacing: 0) {
                OverviewHeading()
                SetupCard(profile: profile, live: false)
            }
            .environmentObject(model)
            .environmentObject(state)
            .environment(\.overviewLayout, layout)
            .environment(\.interfaceStyle, style)
            .frame(width: width - 2 * layout.inset - (layout.compact ? 0 : 10))
            let host = NSHostingView(rootView: content)
            let original = host.fittingSize
            XCTAssertGreaterThan(original.height, 0)
            model.ruleAccess[profile.id] = RuleAccess(source: .unavailable("Offline"), destination: .granted("OK"))
            model.refreshMountedVolume(camera)
            XCTAssertEqual(model.ruleAccess[profile.id]?.source.state, .checking)
            XCTAssertEqual(model.ruleAccess[profile.id]?.destination.state, .granted)
            XCTAssertNotNil(model.attached(to: profile))
            for access in [PermissionCheck.checking(), .granted("OK"), .actionRequired("Check")] {
                model.ruleAccess[profile.id] = RuleAccess(source: access, destination: .granted("OK"))
                model.refreshMountedVolume(camera)
                XCTAssertEqual(model.ruleAccess[profile.id]?.source, access)
                XCTAssertEqual(model.attachedCameraDetail, access.state == .granted ? model.detailText : access.detail)
                XCTAssertEqual(host.fittingSize, original)
            }
            model.isWorking = true
            model.activity = .scanning
            model.statusText = String(repeating: "Checking Camera 001 ", count: 8)
            model.detailText = String(repeating: "Checking the selected folder. ", count: 5)
            XCTAssertFalse(model.showsTransfer)
            XCTAssertEqual(host.fittingSize, original)
            model.isWorking = false
            model.mountedVolumes = []
            XCTAssertNil(model.attachedCameraDetail)
            XCTAssertEqual(host.fittingSize, original)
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
    func testCommittedFileShowsSavedStatusUntilTheNextProgressSample() {
        let rule = UUID()
        var stats = TransferStatistics()
        stats.begin(profileID: rule, resuming: false)
        stats.observe(TransferProgress(profileName: "Camera", filename: "A.MP4", completedBytes: 500,
                                       totalBytes: 500, profileID: rule), uptime: 1)
        stats.stored(ImportLedgerRecord(quickKey: "A", profileID: rule, sourceRelativePath: "A.MP4",
            sourceByteCount: 500, sourceModifiedAt: Date(), contentSHA256: "", copyCheck: .sha256,
            destinationIdentity: "Clips", destinationRelativePath: "A.MP4", status: .imported))
        let model = AppModel(preview: AppConfiguration(), statistics: stats)
        model.isWorking = true
        model.activity = .importing
        XCTAssertTrue(model.showsTransfer)
        XCTAssertEqual(model.menuStatus, String(localized: "已写入账本"))
        let next = TransferProgress(profileName: "Camera", filename: "B.MP4", completedBytes: 0,
                                    totalBytes: 350, profileID: rule)
        model.progress = next
        XCTAssertEqual(model.menuStatus, next.headline(resuming: false))
        model.progress = nil
        model.isWorking = false
        XCTAssertFalse(model.showsTransfer)
        XCTAssertNotEqual(model.menuStatus, String(localized: "已写入账本"))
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
