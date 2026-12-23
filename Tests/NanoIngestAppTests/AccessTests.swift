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
