import XCTest
import NanoIngestCore
@testable import NanoIngestApp

@MainActor
private final class TestRig {
    let root: URL
    let camera: VolumeDescriptor
    let nas: URL
    let database: ImportDatabase
    var settings: AppConfiguration
    var trace: [String] = []
    lazy var coordinator = ImportCoordinator(database: database, configuration: settings,
                                              idleDelay: .milliseconds(50)) { [weak self] change in
        guard let self else { return }
        switch change {
        case .busy(let active): trace.append(active ? "busy" : "ready")
        case .checking: trace.append("scan")
        case .checkingQueue: trace.append("queue")
        case .started(_, let resume): trace.append(resume ? "resume" : "start")
        case .stored: trace.append("record")
        case .progress(let update, _): trace.append(update.readBackBytes == nil ? "progress" : "verify")
        case .finished(let events, _, _): trace += events.map { $0.status.rawValue }
        case .countdown(let volume): trace.append(volume == nil ? "clear" : "delay")
        case .eject(_, let idle): trace.append(idle ? "idleEject" : "eject")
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

    func testAutoImportDefaultsToOnForLegacySettingsAndKeepsTheUsersChoice() throws {
        var old = try JSONDecoder().decode(AppConfiguration.self, from: Data("{}".utf8))
        XCTAssertTrue(old.importOnConnect)
        old.importOnConnect = false
        let decoded = try JSONDecoder().decode(AppConfiguration.self, from: JSONEncoder().encode(old))
        XCTAssertFalse(decoded.importOnConnect)
        XCTAssertEqual(decoded.profiles, old.profiles)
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
    func testPendingEjectIsCancelledOnRemovalReconfigurationRescanAndStop() async throws {
        for change in ["unmount", "setting", "pause", "stop", "rescan", "explicit", "unchanged"] {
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
            try await Task.sleep(for: .milliseconds(120))
            XCTAssertEqual(rig.trace.contains("idleEject"), change == "unchanged")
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
}
