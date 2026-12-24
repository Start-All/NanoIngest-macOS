import XCTest
import CryptoKit
@testable import NanoIngestCore

final class ImportBehaviorTests: XCTestCase {
    func testDirectTransferMatrixAndSourceRetention() async throws {
        for verification in VerificationMode.allCases {
            for conflict in ConflictPolicy.allCases {
                let f = try ImportFixture()
                f.profile.verification = verification
                f.profile.conflictPolicy = conflict
                let clip = try f.clip()
                let original = f.share.appendingPathComponent("clip.MP4")
                let other = Data("else".utf8)
                try other.write(to: original)
                let events = await f.importFiles()
                let event = try XCTUnwrap(events.first)
                XCTAssertEqual(event.status, conflict == .skip ? .skipped : .imported)
                XCTAssertEqual(try Data(contentsOf: original), conflict == .replace ? Data("clip".utf8) : other)
                if conflict == .rename {
                    let target = f.share.appendingPathComponent("clip_2.MP4")
                    XCTAssertEqual(event.destinationPath, target.path)
                    XCTAssertEqual(try Data(contentsOf: target), try Data(contentsOf: clip))
                }
                XCTAssertTrue(FileManager.default.fileExists(atPath: clip.path))
                let duplicates = await f.importFiles()
                XCTAssertTrue(duplicates.isEmpty)
            }
        }
    }

    func testIdenticalDestinationNeverDeletesSource() async throws {
        for policy in ConflictPolicy.allCases {
            let f = try ImportFixture()
            f.profile.deleteSourceAfterVerifiedImport = true
            f.profile.conflictPolicy = policy
            let clip = try f.clip()
            try FileManager.default.copyItem(at: clip, to: f.share.appendingPathComponent(clip.lastPathComponent))
            let events = await f.importFiles()
            XCTAssertEqual(events.map(\.status), [.skipped])
            XCTAssertTrue(FileManager.default.fileExists(atPath: clip.path))
            let records = await f.database.ledgerSnapshot()
            XCTAssertEqual(records.first?.contentSHA256.count, policy == .skip ? 0 : 64)
        }
    }

    func testDirectOnlyAndAlwaysStage() async throws {
        let offline = try ImportFixture(online: false)
        offline.profile.transferMode = .directOnly
        offline.profile.deleteSourceAfterVerifiedImport = true
        let clip = try offline.clip()
        let failed = await offline.importFiles()
        XCTAssertEqual(failed.map(\.status), [.failed])
        XCTAssertFalse(FileManager.default.fileExists(atPath: offline.queue.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: clip.path))
        try FileManager.default.createDirectory(at: offline.share, withIntermediateDirectories: true)
        let sent = await offline.importFiles()
        XCTAssertEqual(sent.map(\.status), [.imported])
        XCTAssertFalse(FileManager.default.fileExists(atPath: clip.path))

        let localFirst = try ImportFixture()
        localFirst.profile.transferMode = .alwaysStage
        localFirst.profile.deleteSourceAfterVerifiedImport = true
        let original = try localFirst.clip()
        let queued = await localFirst.importFiles()
        XCTAssertEqual(queued.map(\.status), [.staged])
        localFirst.profile.enabled = false
        let ignored = await localFirst.resume()
        XCTAssertTrue(ignored.isEmpty)
        localFirst.profile.enabled = true
        let flush = await localFirst.resume()
        XCTAssertEqual(flush.map(\.status), [.imported])
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
    }

    func testNestedFoldersFiltersAndCapturePath() async throws {
        let f = try ImportFixture()
        f.profile.source.relativeFolders = ["DJI_001", "DJI_001/nested"]
        f.profile.source.fileExtensions = [".Mp4", " mov "]
        f.profile.folderTemplate = "{yyyy}/{yyyy-MM-dd}"
        f.profile.filenameTemplate = "{stem}-{HHmmss}"
        try f.clip("nested/A.MOV")
        try f.clip("B.mp4")
        try f.clip("hidden.txt")
        try f.clip(".private.mp4")
        let events = await f.importFiles()
        XCTAssertEqual(events.map(\.status), [.imported, .imported])
        let entries = await f.database.ledgerSnapshot()
        XCTAssertEqual(entries.map(\.destinationRelativePath), [
            "2026/2026-01-01/A-000000.MOV", "2026/2026-01-01/B-000000.mp4"
        ])
        XCTAssertEqual(entries.first?.sourceRelativePath, "DCIM/DJI_001/nested/A.MOV")
    }

    func testReleasedLedgerPreventsRepeatAndPreservesNumberedRetry() async throws {
        let f = try ImportFixture()
        f.profile.folderTemplate = "{yyyy-MM-dd}"
        let original = try f.clip()
        let quickKeyFields = [
            f.profile.id.uuidString, "TEST-UUID", "DCIM/DJI_001/clip.MP4", "4",
            "1767225600", f.share.path, "2026-01-01/clip.MP4"
        ]
        let key = SHA256.hash(data: Data(quickKeyFields.joined(separator: "\u{001F}").utf8))
            .map { String(format: "%02x", $0) }.joined()
        let id = UUID()
        let digest = SHA256.hash(data: try Data(contentsOf: original)).hexString
        let json = """
        [{"id":"\(id)","quickKey":"\(key)","profileID":"\(f.profile.id)","sourceDeviceName":"Osmo Nano",
          "sourceRelativePath":"DCIM/DJI_001/clip.MP4","sourceByteCount":4,"sourceModifiedAt":"2026-01-01T00:00:00Z",
          "contentSHA256":"\(digest)","copyCheck":"sha256","destinationIdentity":"\(f.share.path)",
          "destinationRelativePath":"2026-01-01/clip_2.MP4",
          "stagedRelativePath":"","status":"imported","mediaDate":"2026-01-01T00:00:00Z",
          "mediaTimeZoneIdentifier":"Etc/UTC","updatedAt":"2026-01-01T00:00:00Z"}]
        """
        try FileManager.default.createDirectory(at: f.store, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: f.store.appendingPathComponent("ledger.json"))
        let db = ImportDatabase(baseURL: f.store)
        let engine = TransferEngine(database: db)
        let ignored = await engine.processVolume(f.volume, configuration: f.configuration, progress: { _ in })
        XCTAssertTrue(ignored.isEmpty)
        let count = try await db.requestRetry(recordIDs: [id])
        XCTAssertEqual(count, 1)
        let events = await engine.processVolume(f.volume, configuration: f.configuration, progress: { _ in })
        let result = try XCTUnwrap(events.first)
        XCTAssertTrue(result.isRequestedRetry)
        let target = f.share.appendingPathComponent("2026-01-01/clip_2.MP4")
        XCTAssertEqual(result.destinationPath, target.path)
        XCTAssertEqual(try Data(contentsOf: target), try Data(contentsOf: original))
        let disk = await ImportDatabase(baseURL: f.store).ledgerSnapshot()
        XCTAssertEqual(disk.map(\.id), [id])
        XCTAssertNil(disk.first?.retryRequestedAt)
        XCTAssertEqual(disk.first?.contentSHA256, digest)
        XCTAssertEqual(disk.first?.copyCheck, .sha256)
    }

    func testProgressAndStartAcrossChunks() async throws {
        let f = try ImportFixture()
        let bytes = 9 * 1024 * 1024 + 13
        try f.clip(data: Data(repeating: 0x7a, count: bytes))
        let starts = Recorder<TransferStartContext>()
        let samples = Recorder<TransferProgress>()
        let events = await f.engine.processVolume(f.volume, configuration: f.configuration,
            progress: { samples.add($0) }, onTransferStarted: { starts.add($0) })
        XCTAssertEqual(events.first?.byteCount, Int64(bytes))
        XCTAssertEqual(starts.values.count, 1)
        let offsets = samples.values.filter { $0.readBackBytes == nil }.map(\.completedBytes)
        let readBack = samples.values.compactMap(\.readBackBytes)
        XCTAssertEqual(readBack, Array(Set(readBack)).sorted())
        XCTAssertEqual(readBack.first, 0)
        XCTAssertEqual(readBack.last, Int64(bytes))
        XCTAssertEqual(samples.values.map(\.completedBytes), samples.values.map(\.completedBytes).sorted())
        XCTAssertEqual(offsets, Array(Set(offsets)).sorted())
        XCTAssertEqual(offsets.last, Int64(bytes))
        XCTAssertTrue(samples.values.allSatisfy { $0.totalBytes == Int64(bytes) })
    }

    func testDeviceConstraintsAndNoNetworkSources() async throws {
        let f = try ImportFixture()
        try f.clip()
        f.profile.source.volumeUUID = "test-uuid"
        f.profile.source.deviceVendor = "dji"
        f.profile.source.deviceModel = "nano"
        f.profile.source.requireUSB = true
        let allowed = await f.engine.matchingProfileIDs(for: f.volume, configuration: f.configuration)
        XCTAssertEqual(allowed, [f.profile.id])
        var network = f.volume
        network.isNetwork = true
        let ignored = await f.engine.processVolume(network, configuration: f.configuration, progress: { _ in })
        XCTAssertTrue(ignored.isEmpty)
        f.profile.source.deviceVendor = "Different"
        let wrongDevice = await f.importFiles()
        XCTAssertTrue(wrongDevice.isEmpty)
    }
}
