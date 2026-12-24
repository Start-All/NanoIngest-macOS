import XCTest
import NanoIngestCore
@testable import NanoIngestApp

final class NetworkSharesTests: XCTestCase {
    func testOnlyExactMountSkipsAnExplicitConnection() async throws {
        let requested = try XCTUnwrap(SMBShare("nas.example/Media"))
        let otherHost = try XCTUnwrap(SMBShare("backup.example/Media"))
        let otherPort = try XCTUnwrap(SMBShare("nas.example:1445/Media"))
        let shares = NetworkShares { [otherHost, otherPort] }
        let absent = await shares.connectionStatus(requested, profiles: [], manual: true)
        XCTAssertEqual(absent, .unmounted)
        let present = await shares.connectionStatus(otherHost, profiles: [], manual: true)
        XCTAssertEqual(present, .mounted)
    }

    func testAutomaticConnectionRequiresAnOfflineEnabledDestination() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let share = try XCTUnwrap(SMBShare("nas.example/Media"))
        let shares = NetworkShares { [] }
        let local = IngestProfile(destination: FolderReference(displayPath: folder.path))
        var offline = IngestProfile(destination: FolderReference(displayPath: folder.appendingPathComponent("Offline").path))
        offline.enabled = false
        let ready = await shares.connectionStatus(share, profiles: [local, offline], manual: false)
        XCTAssertEqual(ready, .unnecessary)
        let manual = await shares.connectionStatus(share, profiles: [local], manual: true)
        XCTAssertEqual(manual, .unmounted)
        offline.enabled = true
        let missing = await shares.connectionStatus(share, profiles: [local, offline], manual: false)
        XCTAssertEqual(missing, .unmounted)
        let mounted = await NetworkShares { [share] }.connectionStatus(share, profiles: [offline], manual: false)
        XCTAssertEqual(mounted, .mounted)
    }

    @MainActor
    func testBlankDiscoveryNameDoesNotLeaveStatusChecking() {
        let blank = String(repeating: " ", count: 3)
        let model = AppModel(preview: AppConfiguration(autoConnectSMB: true, bonjourServiceName: blank))
        model.monitoringStarted = true
        model.localNetworkAccess = .checking()
        model.updateNetworkDiscovery()
        XCTAssertEqual(model.localNetworkAccess.state, .notConfigured)
    }
}
