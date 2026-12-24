import XCTest
@testable import NanoIngestCore

/// Deliberately change a simulated camera or share between scan, publish and cleanup.
final class TransferGuardTests: XCTestCase {
    func testAParentDestinationCannotRouteTheCopyBackOntoTheCamera() async throws {
        for mode in TransferMode.allCases {
            let f = try ImportFixture()
            let original = try f.clip()
            f.profile.deleteSourceAfterVerifiedImport = true
            f.profile.destination = FolderReference(displayPath: f.root.path)
            f.profile.folderTemplate = "Camera/Backup"
            f.profile.transferMode = mode
            let events = await f.importFiles()
            XCTAssertEqual(events.map(\.status), [.failed])
            XCTAssertFalse(FileManager.default.fileExists(atPath: f.camera.appendingPathComponent("Backup").path))
            XCTAssertEqual(try Data(contentsOf: original), Data("clip".utf8))
        }
    }

    func testAStagedRouteCannotTargetTheCameraEvenWithASeparateQueue() async throws {
        let f = try ImportFixture()
        let original = try f.clip()
        f.profile.transferMode = .alwaysStage
        f.profile.destination = FolderReference(displayPath: f.camera.path)
        let events = await f.importFiles()
        XCTAssertEqual(events.map(\.status), [.failed])
        let pending = await f.database.stagedByteCount()
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(try Data(contentsOf: original), Data("clip".utf8))
    }

    func testRetryChecksTheRecordedDigestBeforeReplacingOrRestaging() async throws {
        for offline in [true, false] {
            let f = try ImportFixture()
            try f.clip()
            _ = await f.importFiles()
            let history = await f.database.ledgerSnapshot()
            let row = try XCTUnwrap(history.first)
            try await f.database.requestRetry(recordIDs: [row.id])
            let oldDestination = f.root.appendingPathComponent("Moved")
            if offline { try FileManager.default.moveItem(at: f.share, to: oldDestination) }
            // The camera reused the same name, size and second-resolution modification time.
            let current = try f.clip(data: Data("edit".utf8))
            f.profile.deleteSourceAfterVerifiedImport = true
            let events = await f.importFiles()
            XCTAssertEqual(events.map(\.status), [.failed])
            let target = (offline ? oldDestination : f.share).appendingPathComponent("clip.MP4")
            XCTAssertEqual(try Data(contentsOf: target), Data("clip".utf8))
            XCTAssertEqual(try Data(contentsOf: current), Data("edit".utf8))
            let after = await f.database.record(forQuickKey: row.quickKey)
            XCTAssertNotNil(after?.retryRequestedAt)
            XCTAssertEqual(after?.contentSHA256, row.contentSHA256)
            XCTAssertEqual(after?.status, .imported)
        }
    }

    func testSameSizeInPlaceEditWithRestoredModificationDateBlocksRemoval() async throws {
        for editSource in [true, false] {
            let f = try ImportFixture()
            let original = try f.clip()
            let target = f.share.appendingPathComponent("clip.MP4")
            let changed = editSource ? original : target
            f.profile.deleteSourceAfterVerifiedImport = true
            let result = await f.engine.processVolume(f.volume, configuration: f.configuration,
                onRecordStored: { _ in
                    do {
                        let attrs = try FileManager.default.attributesOfItem(atPath: changed.path)
                        let modified = try XCTUnwrap(attrs[.modificationDate])
                        let writer = try FileHandle(forWritingTo: changed)
                        try writer.write(contentsOf: Data("edit".utf8))
                        try writer.close()
                        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: changed.path)
                    } catch { XCTFail(error.localizedDescription) }
                }, progress: { _ in })
            XCTAssertEqual(result.first?.sourceRemoval, .failed)
            XCTAssertEqual(try Data(contentsOf: original), Data((editSource ? "edit" : "clip").utf8))
        }
    }

    func testAReplacedDestinationRootCannotAuthorizeRemoval() async throws {
        let f = try ImportFixture()
        let original = try f.clip()
        f.profile.deleteSourceAfterVerifiedImport = true
        let selected = f.share
        let moved = f.root.appendingPathComponent("NoLongerSelected")
        let result = await f.engine.processVolume(f.volume, configuration: f.configuration,
            onRecordStored: { _ in
                do {
                    try FileManager.default.moveItem(at: selected, to: moved)
                    try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: false)
                } catch { XCTFail(error.localizedDescription) }
            }, progress: { _ in })
        XCTAssertEqual(result.first?.sourceRemoval, .failed)
        XCTAssertEqual(try Data(contentsOf: original), Data("clip".utf8))
    }

    func testReplacementAndQueueDeliveryAlwaysReportAndPerformReadBack() async throws {
        for mode in [VerificationMode.none, .size] {
            let f = try ImportFixture()
            f.profile.conflictPolicy = .replace
            f.profile.verification = mode
            try f.clip()
            let target = f.share.appendingPathComponent("clip.MP4")
            try Data("past".utf8).write(to: target)
            let direct = Recorder<TransferProgress>()
            _ = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                             progress: { direct.add($0) })
            XCTAssertEqual(direct.values.compactMap(\.readBackBytes), [0, 4])
            XCTAssertTrue(direct.values.allSatisfy { $0.verification == .sha256 })
            let first = await f.database.ledgerSnapshot()
            XCTAssertEqual(first.first?.copyCheck, .sha256)

            f.profile.transferMode = .alwaysStage
            try f.clip("second.mov")
            let staging = Recorder<TransferProgress>()
            _ = await f.engine.processVolume(f.volume, configuration: f.configuration,
                                             progress: { staging.add($0) })
            XCTAssertTrue(staging.values.allSatisfy { $0.verification == mode && $0.readBackBytes == nil })
            let delivery = Recorder<TransferProgress>()
            _ = await f.engine.flushStaging(configuration: f.configuration, progress: { delivery.add($0) })
            XCTAssertEqual(delivery.values.compactMap(\.readBackBytes), [0, 4])
            XCTAssertTrue(delivery.values.allSatisfy { $0.verification == .sha256 })
            let records = await f.database.ledgerSnapshot()
            XCTAssertEqual(records.map(\.copyCheck), [.sha256, .sha256])
        }
    }

    func testConflictingDeletionPoliciesHonorCaseAliasesOnTheSameVolume() async throws {
        let f = try ImportFixture()
        let original = try f.clip()
        let alias = f.camera.appendingPathComponent("dcim")
        guard FileManager.default.fileExists(atPath: alias.path) else {
            throw XCTSkip("Case-sensitive test volume")
        }
        f.profile.deleteSourceAfterVerifiedImport = true
        var second = f.profile
        second.id = UUID()
        second.source.authorizationFolder = FolderReference(displayPath: alias.path)
        second.folderTemplate = "Other"
        second.deleteSourceAfterVerifiedImport = false
        f.configuration.profiles.append(second)
        let events = await f.importFiles()
        XCTAssertEqual(events.map(\.status), [.imported, .imported])
        XCTAssertTrue(events.compactMap(\.sourceRemoval).isEmpty)
        XCTAssertEqual(try Data(contentsOf: original), Data("clip".utf8))
    }

    func testScanRejectsChangedSourceEvenIfSizeAndDateStayTheSame() async throws {
        let f = try ImportFixture()
        try f.clip()
        let scanner = try MediaScanner(volume: f.volume, matcher: f.profile.source)
        let clip = try XCTUnwrap(scanner.clips().first)
        try Data("edit".utf8).write(to: clip.url, options: .atomic)
        try FileManager.default.setAttributes([.modificationDate: ImportFixture.stamp], ofItemAtPath: clip.url.path)
        do {
            _ = try await ImportPlan.camera(clip, in: scanner.root, volume: f.volume,
                                            profile: f.profile, database: f.database)
            XCTFail("No plan may use a camera file swapped after discovery")
        } catch NanoIngestError.verificationFailed {}
    }

    func testDeliveryRefusesABookmarkForADifferentFolderWithTheSameDisplayPath() async throws {
        let f = try ImportFixture(online: false)
        try f.clip()
        _ = await f.importFiles()
        let other = f.root.appendingPathComponent("Other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        let otherFolder = try FolderReference.make(from: other)
        f.profile.destination.bookmarkData = otherFolder.bookmarkData
        let events = await f.resume()
        XCTAssertEqual(events.map(\.status), [.failed])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: other.path).isEmpty)
        let queued = await f.database.stagedByteCount()
        XCTAssertEqual(queued, 4)
    }

    func testDirectCopyRefusesABookmarkForAnUnrelatedFolder() async throws {
        let f = try ImportFixture()
        let original = try f.clip()
        let other = f.root.appendingPathComponent("Other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        f.profile.destination.bookmarkData = try FolderReference.make(from: other).bookmarkData
        f.profile.deleteSourceAfterVerifiedImport = true
        let result = await f.importFiles()
        XCTAssertEqual(result.map(\.status), [.failed])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: other.path).isEmpty)
        XCTAssertEqual(try Data(contentsOf: original), Data("clip".utf8))
    }

    func testUnknownRemovabilityDoesNotSatisfyARequiredFilter() throws {
        let f = try ImportFixture()
        var device = f.volume
        device.isRemovable = nil
        XCTAssertFalse(f.profile.matches(device))
        f.profile.source.requireRemovable = false
        XCTAssertTrue(f.profile.matches(device))
    }

    func testUncreatedQueueBehindCameraAliasIsRejectedBeforeCreatingFolders() async throws {
        let f = try ImportFixture(online: false)
        let original = try f.clip()
        let alias = f.root.appendingPathComponent("Mounted")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: f.camera)
        let folder = alias.appendingPathComponent("New/Queue", isDirectory: true)
        f.configuration.stagingFolder = FolderReference(displayPath: folder.path)
        let events = await f.importFiles()
        XCTAssertEqual(events.map(\.status), [.failed])
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.camera.appendingPathComponent("New").path))
        XCTAssertEqual(try Data(contentsOf: original), Data("clip".utf8))
    }

    func testSourceBookmarkCannotAuthorizeAnotherFolderOnTheSameCamera() async throws {
        let f = try ImportFixture()
        let alternate = f.camera.appendingPathComponent("Other", isDirectory: true)
        let clips = alternate.appendingPathComponent("DJI_001", isDirectory: true)
        try FileManager.default.createDirectory(at: clips, withIntermediateDirectories: true)
        let original = clips.appendingPathComponent("foreign.MP4")
        try Data([4]).write(to: original)
        var source = f.profile.source.authorizationFolder
        source.bookmarkData = try FolderReference.make(from: alternate).bookmarkData
        f.profile.source.authorizationFolder = source
        f.profile.deleteSourceAfterVerifiedImport = true
        XCTAssertThrowsError(try source.readableSource(folders: ["DJI_001"]))
        XCTAssertThrowsError(try source.existingFileURL(relativePath: "DJI_001/foreign.MP4"))
        XCTAssertThrowsError(try source.testWrite(createQueue: false))
        let result = await f.importFiles()
        XCTAssertEqual(result.map(\.status), [.failed])
        XCTAssertEqual(try Data(contentsOf: original), Data([4]))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: f.share.path).isEmpty)
    }

    func testMatchingSourceBookmarkAndPathAliasesRemainUsable() async throws {
        let f = try ImportFixture()
        try f.clip()
        let dcim = f.camera.appendingPathComponent("DCIM", isDirectory: true)
        let alias = f.root.appendingPathComponent("Selected")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: dcim)
        var source = try FolderReference.make(from: dcim)
        source.displayPath = alias.path
        XCTAssertTrue(try source.readableSource(folders: ["DJI_001"]))
        source.displayPath = dcim.path
        f.profile.source.authorizationFolder = source
        let result = await f.importFiles()
        XCTAssertEqual(result.map(\.status), [.imported])
    }
}
