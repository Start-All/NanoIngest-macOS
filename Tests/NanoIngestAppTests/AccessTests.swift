import XCTest
import NanoIngestCore
@testable import NanoIngestApp

final class AccessTests: XCTestCase {
    func testPassiveChecksDoNotCreateMissingFoldersAndFailuresAreIndependent() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let destination = base.appendingPathComponent("destination")
        let queue = base.appendingPathComponent("queue")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let access = PermissionSupport()
        var rule = IngestProfile(destination: FolderReference(displayPath: destination.path))
        rule.source.authorizationFolder = FolderReference(displayPath: base.appendingPathComponent("offline").path)
        let missing = IngestProfile(destination: FolderReference(displayPath: base.appendingPathComponent("share").path))
        let configuration = AppConfiguration(profiles: [rule, missing], stagingFolder: FolderReference(displayPath: queue.path))
        let report = await access.inspect(configuration)
        XCTAssertEqual(report?.profiles[rule.id]?.destination.state, .granted)
        XCTAssertEqual(report?.profiles[rule.id]?.source.state, .unavailable)
        XCTAssertEqual(report?.profiles[missing.id]?.source.state, .notConfigured)
        XCTAssertEqual(report?.profiles[missing.id]?.destination.state, .unavailable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: queue.path))
        let probe = await access.checkStorage(configuration.stagingFolder, queue: true, test: true)
        XCTAssertEqual(probe.state, .granted)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: queue.path).isEmpty)
        let unavailable = await access.checkStorage(missing.destination, queue: false, test: true)
        XCTAssertEqual(unavailable.state, .unavailable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.destination.displayPath))
    }

    func testScopedFolderRoundTripUsesOnlySelectedPath() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("DJI_001"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let selection = try FolderReference.make(from: root)
        XCTAssertEqual(try selection.resolvedURL().standardizedFileURL.path, root.standardizedFileURL.path)
        XCTAssertTrue(try selection.readableSource(folders: ["DJI_001"]))
        XCTAssertFalse(try selection.readableSource(folders: ["Unrelated"]))
        XCTAssertThrowsError(try selection.readableSource(folders: [".."]))
        try selection.testWrite(createQueue: false)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["DJI_001"])
    }

    @MainActor
    func testPairAndManualChecksUseTheSameMountIdentityWhilePaused() {
        let mount = URL(fileURLWithPath: "/Volumes/CameraDemo", isDirectory: true)
        let folder = FolderReference(displayPath: mount.appendingPathComponent("DCIM/DJI_001").path)
        let volume = VolumeDescriptor(mountURL: mount, volumeName: "CameraDemo", volumeUUID: UUID().uuidString,
                                      deviceProtocol: "USB", isRemovable: false)
        var rule = IngestProfile(destination: FolderReference(displayPath: "/Volumes/ExampleNAS/Clips"))
        rule.source.pair(folder, on: volume)
        XCTAssertTrue(rule.matches(volume))
        XCTAssertEqual(rule.source.authorizationFolder, folder)
        XCTAssertEqual(rule.source.relativeFolders, ["."])
        var other = volume
        other.volumeUUID = UUID().uuidString
        let model = AppModel(preview: AppConfiguration(profiles: [rule], importOnConnect: false))
        model.finishManualScan(nil)
        XCTAssertEqual(model.scanFeedback, .unavailable)
        model.finishManualScan([])
        XCTAssertEqual(model.scanFeedback, .noMatch)
        model.finishManualScan([other])
        XCTAssertEqual(model.scanFeedback, .noMatch)
        XCTAssertTrue(model.canScan)
        XCTAssertFalse(model.showsTransfer)
        model.finishManualScan([other, volume])
        XCTAssertNil(model.scanFeedback)
        XCTAssertFalse(model.configuration.importOnConnect)
        XCTAssertFalse(model.showsTransfer)
    }

    func testPairingRespectsAnExplicitScanScopeAndDeviceFilters() {
        let mount = URL(fileURLWithPath: "/Volumes/CameraDemo", isDirectory: true)
        let volume = VolumeDescriptor(mountURL: mount, volumeName: "CameraDemo", deviceProtocol: "USB",
                                      isRemovable: true)
        var rule = IngestProfile()
        rule.source.requireUSB = true
        rule.source.relativeFolders = ["Selected", "Other"]
        rule.source.pair(FolderReference(displayPath: mount.appendingPathComponent("DCIM/DJI_001").path), on: volume)
        XCTAssertEqual(rule.source.relativeFolders, ["Selected", "Other"])
        XCTAssertTrue(rule.matches(volume))
        var network = volume
        network.isNetwork = true
        XCTAssertFalse(rule.matches(network))
        var other = volume
        other.deviceProtocol = "Thunderbolt"
        XCTAssertFalse(rule.matches(other))
    }

    func testDeviceChangeReusesAMountPathWithoutSuppressingNewVolume() {
        var gate = MountEventDeduplicator()
        var volume = VolumeDescriptor(mountURL: URL(fileURLWithPath: "/Example"), volumeName: "CameraDemo")
        XCTAssertTrue(gate.shouldEmit(volume))
        XCTAssertFalse(gate.shouldEmit(volume))
        volume.volumeUUID = UUID().uuidString
        XCTAssertTrue(gate.shouldEmit(volume))
        XCTAssertFalse(gate.shouldEmit(volume))
    }
}
