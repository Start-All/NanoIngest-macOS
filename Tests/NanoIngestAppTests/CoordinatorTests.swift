import Combine
import XCTest
@testable import NanoIngestCore
@testable import NanoIngestApp

@MainActor
private final class TestRig {
    let root: URL
    let camera: VolumeDescriptor
    let nas: URL
    let database: ImportDatabase
    var settings: AppConfiguration
    var trace: [String] = []
    var idleDelay: Duration = .seconds(10)
    var onIdleEject: (() -> Void)?
    var onChecking: (() -> Void)?
    lazy var coordinator = ImportCoordinator(database: database, configuration: settings,
                                              idleDelay: idleDelay) { [weak self] change in
        guard let self else { return }
        switch change {
        case .busy(let active): trace.append(active ? "busy" : "ready")
        case .checking:
            trace.append("scan")
            onChecking?()
        case .checkingQueue: trace.append("queue")
        case .started(_, let resume): trace.append(resume ? "resume" : "start")
        case .stored: trace.append("record")
        case .progress(let update, _): trace.append(update.readBackBytes == nil ? "progress" : "verify")
        case .finished(let events, _, _): trace += events.map { $0.status.rawValue }
        case .countdown(let volume): trace.append(volume == nil ? "clear" : "delay")
        case .eject(_, let idle):
            trace.append(idle ? "idleEject" : "eject")
            if idle { onIdleEject?() }
        }
    }

    init(clip: Bool) throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let mount = base.appendingPathComponent("CameraDemo", isDirectory: true)
        let source = mount.appendingPathComponent("DCIM")
        let folder = source.appendingPathComponent("DJI_001")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if clip { try Data([1]).write(to: folder.appendingPathComponent("tiny.MP4")) }
        root = base
        camera = VolumeDescriptor(mountURL: mount, volumeName: "Osmo Nano", deviceProtocol: "USB", isRemovable: true)
        nas = base.appendingPathComponent("NAS")
        database = ImportDatabase(baseURL: base.appendingPathComponent("State"))
        var rule = IngestProfile(destination: FolderReference(displayPath: nas.path), folderTemplate: "",
                                 autoEject: true, autoEjectWhenNoMedia: true)
        rule.source.authorizationFolder = FolderReference(displayPath: source.path)
        settings = AppConfiguration(profiles: [rule],
            stagingFolder: FolderReference(displayPath: base.appendingPathComponent("Queue").path))
    }

    func connectNAS() throws {
        try FileManager.default.createDirectory(at: nas, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }
}

final class CoordinatorTests: XCTestCase {

    @MainActor
    func testSuccessfulQueueDrainDoesNotHideAnEarlierCameraFailureInTheSameRun() async throws {
        let rig = try TestRig(clip: true)
        rig.settings.profiles[0].autoEject = false
        rig.settings.profiles[0].autoEjectWhenNoMedia = false
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        defer { model.coordinator.stop() }
        model.coordinator.mounted(rig.camera)
        try await awaitSnapshot(model)
        XCTAssertEqual(model.library.queued.count, 1)

        try rig.connectNAS()
        let source = rig.camera.mountURL.appendingPathComponent("DCIM")
        let moved = rig.camera.mountURL.appendingPathComponent("Unavailable")
        try FileManager.default.moveItem(at: source, to: moved)
        model.coordinator.mounted(rig.camera, manual: true)
        try await awaitSnapshot(model)
        XCTAssertTrue(model.library.queued.isEmpty)
        XCTAssertEqual(try Data(contentsOf: rig.nas.appendingPathComponent("tiny.MP4")), Data([1]))
        let warning = try XCTUnwrap(model.recentEvents.first(where: { $0.status == .failed }))
        XCTAssertEqual(model.activity, .issue)
        XCTAssertEqual(model.detailText, warning.message)
        XCTAssertFalse(model.showsVerifiedCompletion)

        // A new run after recovery can show success again.
        try FileManager.default.moveItem(at: moved, to: source)
        try Data([2]).write(to: source.appendingPathComponent("DJI_001/new.MP4"))
        model.coordinator.mounted(rig.camera, manual: true)
        try await awaitSnapshot(model)
        XCTAssertTrue(model.showsVerifiedCompletion)
    }

    @MainActor
    private func awaitSnapshot(_ model: AppModel) async throws {
        await model.coordinator.waitForWork()
        let until = ContinuousClock.now.advanced(by: .seconds(5))
        while model.readingLedger && ContinuousClock.now < until {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertFalse(model.readingLedger)
        XCTAssertFalse(model.showsTransfer)
        XCTAssertNil(model.currentRoute)
        XCTAssertFalse(model.isWorking)
    }

    @MainActor
    func testLiveOverviewFollowsOfflineCopyAndResumeWithoutCamera() async throws {
        let rig = try TestRig(clip: true)
        rig.settings.profiles[0].autoEject = false
        rig.settings.profiles[0].autoEjectWhenNoMedia = false
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        let navigation = LibraryState()
        navigation.navigate(.history)
        var routes: [String] = []
        var checks = 0
        let observer = model.$progress.compactMap { $0 }.sink { sample in
            XCTAssertTrue(model.showsTransfer)
            XCTAssertEqual(navigation.screen, .history)
            if sample.readBackBytes != nil { checks += 1 }
            if sample.completedBytes == 0 {
                routes.append(sample.writingToQueue ? "queue" : model.statistics.resuming ? "resume" : "direct")
            }
        }
        defer { observer.cancel(); model.coordinator.stop() }

        model.coordinator.mounted(rig.camera)
        try await awaitSnapshot(model)
        let staged = try XCTUnwrap(model.library.queued.first)
        XCTAssertEqual(model.library.queuedBytes, 1)
        XCTAssertEqual(model.statistics.staged, 1)
        XCTAssertEqual(model.statistics.verified, 1)
        XCTAssertEqual(staged.copyCheck, .sha256)
        XCTAssertEqual(model.activity, .staged)
        XCTAssertEqual(routes, ["queue"])
        XCTAssertTrue(model.canResume)
        let queuedPath = try XCTUnwrap(staged.stagedRelativePath)
        let queued = rig.root.appendingPathComponent("Queue").appendingPathComponent(queuedPath)
        XCTAssertEqual(try Data(contentsOf: queued), Data([1]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: rig.camera.mountURL
            .appendingPathComponent("DCIM/DJI_001/tiny.MP4").path))

        model.coordinator.unmounted(rig.camera.mountURL)
        try FileManager.default.removeItem(at: rig.camera.mountURL)
        try rig.connectNAS()
        model.coordinator.resume(manual: true)
        try await awaitSnapshot(model)
        XCTAssertTrue(model.library.queued.isEmpty)
        XCTAssertFalse(model.canResume)
        XCTAssertEqual(model.ledgerRecords.map(\.status), [.imported])
        XCTAssertEqual(model.ledgerRecords.first?.id, staged.id)
        XCTAssertEqual(model.ledgerRecords.first?.contentSHA256, staged.contentSHA256)
        XCTAssertEqual(model.statistics.bytes, 1)
        XCTAssertTrue(model.statistics.resuming)
        XCTAssertEqual(model.statistics.verified, 1)
        XCTAssertEqual(model.activity, .complete)
        XCTAssertTrue(model.detailText.contains("SHA-256"))
        XCTAssertEqual(routes, ["queue", "resume"])
        XCTAssertEqual(checks, 4)
        XCTAssertFalse(FileManager.default.fileExists(atPath: queued.path))
        XCTAssertEqual(try Data(contentsOf: rig.nas.appendingPathComponent("tiny.MP4")), Data([1]))
    }

    @MainActor
    func testDirectCopyAndDedupeShowNoPhantomVerificationOrTransfer() async throws {
        for mode in VerificationMode.allCases {
            let rig = try TestRig(clip: true)
            try rig.connectNAS()
            rig.settings.profiles[0].autoEject = false
            rig.settings.profiles[0].autoEjectWhenNoMedia = false
            rig.settings.profiles[0].verification = mode
            let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
            var openings = 0
            let observer = model.$progress.compactMap { $0 }.sink { sample in
                if sample.completedBytes == 0 { openings += 1 }
                XCTAssertFalse(sample.writingToQueue)
                XCTAssertTrue(model.showsTransfer)
            }
            defer { observer.cancel(); model.coordinator.stop() }
            model.coordinator.mounted(rig.camera)
            try await awaitSnapshot(model)
            XCTAssertEqual(model.statistics.imported, 1)
            XCTAssertEqual(model.detailText.contains("SHA-256"), mode == .sha256)
            XCTAssertEqual(model.statistics.verified, mode == .sha256 ? 1 : 0)
            XCTAssertEqual(model.statistics.sizeChecked, mode == .size ? 1 : 0)
            XCTAssertEqual(model.statistics.unchecked, mode == .none ? 1 : 0)
            model.coordinator.mounted(rig.camera, manual: true)
            try await awaitSnapshot(model)
            XCTAssertEqual(openings, 1)
            XCTAssertEqual(model.activity, .idle)
            XCTAssertEqual(model.ledgerRecords.count, 1)
            XCTAssertEqual(try Data(contentsOf: rig.nas.appendingPathComponent("tiny.MP4")), Data([1]))
        }
    }

    @MainActor
    func testPausedAutomationStillDrainsTheQueueAndAllowsAnExplicitCheck() async throws {
        let rig = try TestRig(clip: true)
        rig.settings.importOnConnect = false
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.isEmpty)
        rig.coordinator.mounted(rig.camera, manual: true)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.contains("staged"))
        rig.trace = []
        try rig.connectNAS()
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertFalse(rig.trace.contains("scan"))
        XCTAssertTrue(rig.trace.contains("imported"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: rig.nas.appendingPathComponent("tiny.MP4").path))
        rig.coordinator.stop()
    }

    @MainActor
    func testSwitchingOffBeforeTheWorkerStartsWithdrawsTheCameraJob() async throws {
        let rig = try TestRig(clip: true)
        rig.coordinator.mounted(rig.camera)
        rig.settings.importOnConnect = false
        rig.coordinator.configure(rig.settings)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.isEmpty)
        rig.settings.importOnConnect = true
        rig.coordinator.configure(rig.settings)
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.contains("scan"))
        rig.coordinator.stop()
    }

    func testAutoImportDefaultsToOnAndKeepsTheUsersChoice() throws {
        var settings = AppConfiguration()
        XCTAssertTrue(settings.importOnConnect)
        settings.importOnConnect = false
        let decoded = try JSONDecoder().decode(AppConfiguration.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(decoded.importOnConnect)
        XCTAssertEqual(decoded.profiles, settings.profiles)
    }

    @MainActor
    func testMountBurstCoalescesAndOneByteCopyReportsInOrder() async throws {
        let rig = try TestRig(clip: true)
        try rig.connectNAS()
        for _ in 0..<10 { rig.coordinator.mounted(rig.camera) }
        await rig.coordinator.waitForWork()
        XCTAssertEqual(rig.trace, ["scan", "busy", "start", "progress", "progress", "verify", "verify", "record", "imported", "eject", "ready"])
        rig.coordinator.stop()
    }

    @MainActor
    func testQueueResumesAfterRestartWithCameraGone() async throws {
        let rig = try TestRig(clip: true)
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.contains("staged"))
        rig.coordinator.unmounted(rig.camera.mountURL)
        rig.coordinator.stop()
        try FileManager.default.removeItem(at: rig.camera.mountURL)
        try rig.connectNAS()
        let reopened = ImportDatabase(baseURL: rig.root.appendingPathComponent("State"))
        var completions = 0
        let next = ImportCoordinator(database: reopened, configuration: rig.settings) {
            if case .finished(let events, true, _) = $0 { completions += events.count }
        }
        for _ in 0..<4 { next.resume() }
        await next.waitForWork()
        XCTAssertEqual(completions, 1)
        XCTAssertEqual(try Data(contentsOf: rig.nas.appendingPathComponent("tiny.MP4")), Data([1]))
        next.stop()
    }

    @MainActor
    func testQueuePreflightFailureBlocksIdleEjectBeforeTheCountdownStarts() async throws {
        let rig = try TestRig(clip: true)
        defer { rig.coordinator.stop() }
        rig.settings.profiles[0].autoEject = false
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        let staged = await rig.database.ledgerSnapshot()
        var record = try XCTUnwrap(staged.first)
        record.contentSHA256 = ""
        try await rig.database.upsert(record)

        try rig.connectNAS()
        rig.trace = []
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.contains("failed"))
        XCTAssertFalse(rig.trace.contains("resume"))
        XCTAssertFalse(rig.trace.contains("delay"))
        XCTAssertFalse(rig.trace.contains("idleEject"))
    }

    @MainActor
    func testQueueFailureOnReconnectCancelsExistingCountdownAndReportsEachFile() async throws {
        let rig = try TestRig(clip: true)
        try Data([2]).write(to: rig.camera.mountURL.appendingPathComponent("DCIM/DJI_001/second.MP4"))
        rig.settings.profiles[0].autoEject = false
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        rig.coordinator.stop()
        let staged = await rig.database.ledgerSnapshot()
        XCTAssertEqual(staged.count, 2)
        for var record in staged {
            record.contentSHA256 = ""
            try await rig.database.upsert(record)
        }

        // An offline destination alone does not prevent idle ejection.
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        defer { model.coordinator.stop() }
        model.coordinator.mounted(rig.camera)
        try await awaitSnapshot(model)
        XCTAssertEqual(model.waitingForEject, rig.camera)

        try rig.connectNAS()
        model.coordinator.resume()
        try await awaitSnapshot(model)
        XCTAssertNil(model.waitingForEject)
        XCTAssertEqual(model.activity, .issue)
        XCTAssertTrue(model.statistics.resuming)
        XCTAssertEqual(model.statistics.failures, 2)
        XCTAssertEqual(model.library.queued.count, 2)
        let names = model.recentEvents.map { ($0.sourcePath as NSString).lastPathComponent }
        XCTAssertEqual(names.sorted(), ["second.MP4", "tiny.MP4"])
    }

    @MainActor
    func testIdleCountdownEjectsOnceWhenLeftAlone() async throws {
        let rig = try TestRig(clip: false)
        let completed = expectation(description: "Idle eject after countdown")
        completed.assertForOverFulfill = true
        rig.onIdleEject = { completed.fulfill() }
        rig.idleDelay = .milliseconds(10)
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        await fulfillment(of: [completed], timeout: 5)
        XCTAssertEqual(rig.trace.filter { ["delay", "clear", "idleEject"].contains($0) },
                       ["delay", "clear", "idleEject"])
        rig.coordinator.stop()
    }

    @MainActor
    func testPendingEjectIsCancelledOnRemovalReconfigurationRescanAndStop() async throws {
        for change in ["unmount", "setting", "pause", "stop", "rescan", "explicit"] {
            let rig = try TestRig(clip: false)
            rig.coordinator.mounted(rig.camera)
            await rig.coordinator.waitForWork()
            XCTAssertTrue(rig.trace.contains("delay"))
            switch change {
            case "unmount": rig.coordinator.unmounted(rig.camera.mountURL)
            case "pause":
                rig.settings.importOnConnect = false
                rig.coordinator.configure(rig.settings)
            case "setting":
                rig.settings.profiles[0].autoEjectWhenNoMedia = false
                rig.coordinator.configure(rig.settings)
            case "stop": rig.coordinator.stop()
            case "rescan":
                rig.coordinator.mounted(rig.camera)
                await rig.coordinator.waitForWork()
                XCTAssertEqual(rig.trace.filter { $0 == "delay" }.count, 2)
                rig.coordinator.cancelCountdown()
            case "explicit": rig.coordinator.cancelCountdown()
            default: break
            }
            // A cancellation clears the countdown synchronously. The normal
            // 10-second delay never has to elapse in this test.
            XCTAssertEqual(rig.trace.filter { $0 == "clear" }.count, change == "rescan" ? 2 : 1, change)
            XCTAssertFalse(rig.trace.contains("idleEject"), change)
            rig.coordinator.stop()
        }
    }

    @MainActor
    func testPartialRuleFailureBlocksEjectionAndUnrelatedVolumesDoNotScan() async throws {
        let rig = try TestRig(clip: true)
        try rig.connectNAS()
        var other = rig.settings.profiles[0]
        other.id = UUID()
        other.source.relativeFolders = ["Missing"]
        other.autoEject = false
        rig.settings.profiles.append(other)
        var unrelated = rig.camera
        unrelated.volumeName = "Other"
        rig.coordinator.mounted(unrelated)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.isEmpty)
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.contains("imported"))
        XCTAssertTrue(rig.trace.contains("failed"))
        XCTAssertFalse(rig.trace.contains("delay"))
        XCTAssertFalse(rig.trace.contains("eject"))
        rig.coordinator.stop()
    }

    @MainActor
    func testNoMediaNeedsUnanimousOptInAndTwoChosenFolders() async throws {
        let rig = try TestRig(clip: false)
        var other = rig.settings.profiles[0]
        other.id = UUID()
        other.autoEjectWhenNoMedia = false
        rig.settings.profiles.append(other)
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertFalse(rig.trace.contains("delay"))
        rig.trace = []
        rig.coordinator.configure(AppConfiguration())
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertTrue(rig.trace.isEmpty)
    }

    @MainActor
    func testPausingCannotWithdrawAnExplicitCheckCoalescedWithAMount() async throws {
        let rig = try TestRig(clip: true)
        try rig.connectNAS()
        defer { rig.coordinator.stop() }
        rig.coordinator.mounted(rig.camera)
        rig.coordinator.mounted(rig.camera, manual: true)
        rig.settings.importOnConnect = false
        rig.coordinator.configure(rig.settings)
        await rig.coordinator.waitForWork()
        XCTAssertEqual(rig.trace.filter { $0 == "scan" }.count, 1)
        XCTAssertEqual(rig.trace.filter { $0 == "imported" }.count, 1)
    }

    @MainActor
    func testStopAndImmediateRestartDrainsReplacementWorker() async throws {
        let rig = try TestRig(clip: true)
        try rig.connectNAS()
        defer { rig.coordinator.stop() }
        rig.coordinator.mounted(rig.camera)
        rig.coordinator.stop()
        rig.coordinator.mounted(rig.camera)
        await rig.coordinator.waitForWork()
        XCTAssertEqual(rig.trace.last, "ready")
        XCTAssertEqual(rig.trace.filter { $0 == "imported" }.count, 1)
    }

    @MainActor
    func testRetryRequiresTheOriginalRouteButCancellationAndRemovalRemainAvailable() async throws {
        let rig = try TestRig(clip: true)
        try rig.connectNAS()
        rig.settings.profiles[0].autoEject = false
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        defer { model.coordinator.stop() }
        model.coordinator.mounted(rig.camera)
        XCTAssertTrue(model.hasPendingWork)
        await model.waitForPendingWork()
        try await awaitSnapshot(model)
        let item = try XCTUnwrap(model.ledgerRecords.first)
        let ids: Set<UUID> = [item.id]

        model.configuration.profiles[0].destination = FolderReference(displayPath: rig.root.path)
        model.requestRetransfer(recordIDs: ids)
        XCTAssertNotNil(model.presentedError)
        XCTAssertFalse(model.hasPendingWork)
        model.configuration.profiles = []
        model.presentedError = nil
        model.requestRetransfer(recordIDs: ids)
        XCTAssertNotNil(model.presentedError)
        XCTAssertFalse(model.hasPendingWork)

        model.presentedError = nil
        model.configuration = rig.settings
        model.requestRetransfer(recordIDs: ids)
        XCTAssertTrue(model.hasPendingWork)
        XCTAssertFalse(model.canChangeFolders)
        await model.waitForPendingWork()
        try await awaitSnapshot(model)
        XCTAssertNotNil(model.ledgerRecords.first?.retryRequestedAt)
        XCTAssertNil(model.presentedError)

        model.configuration.profiles = []
        model.cancelRetransfer(recordIDs: ids)
        await model.waitForPendingWork()
        try await awaitSnapshot(model)
        XCTAssertEqual(model.ledgerRecords.first?.id, item.id)
        XCTAssertNil(model.ledgerRecords.first?.retryRequestedAt)
        model.removeLedgerRecords(recordIDs: ids)
        await model.waitForPendingWork()
        try await awaitSnapshot(model)
        XCTAssertTrue(model.ledgerRecords.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: rig.nas.appendingPathComponent("tiny.MP4").path))
    }

    @MainActor
    func testDuplicatingARuleNeedsSeparateCleanupConsentAndIdleState() throws {
        let rig = try TestRig(clip: false)
        rig.settings.profiles[0].deleteSourceAfterVerifiedImport = true
        let original = rig.settings.profiles[0]
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        model.isWorking = true
        XCTAssertNil(model.addProfile())
        XCTAssertNil(model.duplicateProfile(original.id))
        model.removeProfile(original.id)
        XCTAssertEqual(model.configuration.profiles, [original])
        model.isWorking = false
        let duplicate = try XCTUnwrap(model.duplicateProfile(original.id))
        XCTAssertNotEqual(duplicate, original.id)
        let copy = try XCTUnwrap(model.configuration.profiles.first { $0.id == duplicate })
        XCTAssertFalse(copy.enabled)
        XCTAssertFalse(copy.deleteSourceAfterVerifiedImport)
        XCTAssertEqual(copy.source, original.source)
        XCTAssertEqual(copy.destination, original.destination)
        XCTAssertTrue(model.configuration.profiles[0].deleteSourceAfterVerifiedImport)
    }

    @MainActor
    func testLedgerEditPublishesAndReleasesTheManualActionLock() async throws {
        let rig = try TestRig(clip: true)
        rig.settings.profiles[0].autoEject = false
        try Data([2]).write(to: rig.camera.mountURL.appendingPathComponent("DCIM/DJI_001/second.MP4"))
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        defer { model.coordinator.stop() }
        model.coordinator.mounted(rig.camera)
        try await awaitSnapshot(model)
        XCTAssertEqual(model.library.queued.count, 2)
        var editing: [Bool] = []
        let observer = model.$maintenanceTask.sink { editing.append($0 != nil) }
        defer { observer.cancel() }
        let first = try XCTUnwrap(model.library.queued.first)
        model.removeLedgerRecords(recordIDs: [first.id])
        XCTAssertFalse(model.canScan)
        XCTAssertFalse(model.canToggleAutomaticImport)
        XCTAssertFalse(model.canResume)
        await model.waitForPendingWork()
        try await awaitSnapshot(model)
        XCTAssertEqual(editing, [false, true, false])
        XCTAssertEqual(model.library.queued.count, 1)
        XCTAssertTrue(model.canScan)
        XCTAssertTrue(model.canToggleAutomaticImport)
        XCTAssertTrue(model.canResume)
        XCTAssertTrue(model.canChangeFolders)
    }

    @MainActor
    func testInstallingSettingsCannotOrphanTheQueue() async throws {
        let rig = try TestRig(clip: true)
        rig.settings.profiles[0].autoEject = false
        let model = AppModel(dataDirectory: rig.root.appendingPathComponent("State"), preview: rig.settings)
        defer { model.coordinator.stop() }
        model.coordinator.mounted(rig.camera)
        try await awaitSnapshot(model)
        XCTAssertEqual(model.library.queued.count, 1)
        var conflicting = rig.settings
        conflicting.stagingFolder = FolderReference(displayPath: rig.root.path)
        XCTAssertThrowsError(try model.installConfiguration(conflicting))
        conflicting = rig.settings
        conflicting.profiles[0].destination = FolderReference(displayPath: rig.root.path)
        XCTAssertThrowsError(try model.installConfiguration(conflicting))
        XCTAssertFalse(FileManager.default.fileExists(atPath: model.settings.file.url.path))
        XCTAssertEqual(model.configuration, rig.settings)
    }

    @MainActor
    func testDisconnectWaitingForLedgerDoesNotReportEmptyCamera() async throws {
        let rig = try TestRig(clip: true)
        defer { rig.coordinator.stop() }
        let began = expectation(description: "Camera accepted during a ledger edit")
        rig.onChecking = { began.fulfill() }
        await rig.database.sessions.perform {
            await MainActor.run { rig.coordinator.mounted(rig.camera) }
            let result = await XCTWaiter.fulfillment(of: [began], timeout: 5)
            XCTAssertEqual(result, .completed)
            await MainActor.run { rig.coordinator.unmounted(rig.camera.mountURL) }
        }
        await rig.coordinator.waitForWork()
        XCTAssertEqual(rig.trace, ["scan", "busy", "failed", "ready"])
        let rows = await rig.database.ledgerSnapshot()
        XCTAssertTrue(rows.isEmpty)
    }

    @MainActor
    func testFailedSourceCleanupDoesNotTriggerSuccessfulEject() async throws {
        let rig = try TestRig(clip: true)
        try rig.connectNAS()
        rig.settings.profiles[0].deleteSourceAfterVerifiedImport = true
        let published = rig.nas.appendingPathComponent("tiny.MP4")
        let database = ImportDatabase(baseURL: rig.root.appendingPathComponent("State")) { data, url in
            try PrivateFileStore.replace(data, at: url)
            try Data([2]).write(to: published, options: .atomic)
        }
        var cleanup: SourceRemoval?
        var eject = false
        let coordinator = ImportCoordinator(database: database, configuration: rig.settings) { change in
            if case .finished(let events, _, _) = change { cleanup = events.first?.sourceRemoval }
            if case .eject = change { eject = true }
        }
        defer { coordinator.stop() }
        coordinator.mounted(rig.camera)
        await coordinator.waitForWork()
        XCTAssertEqual(cleanup, .failed)
        XCTAssertFalse(eject)
    }
}
