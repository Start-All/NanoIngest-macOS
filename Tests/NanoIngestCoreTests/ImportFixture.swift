import Foundation
@testable import NanoIngestCore

/// The camera, NAS, queue, settings and database all live under one disposable directory.
final class ImportFixture {
    let root: URL
    let camera: URL
    let source: URL
    let share: URL
    let queue: URL
    let store: URL
    let database: ImportDatabase
    let engine: TransferEngine
    let volume: VolumeDescriptor
    var configuration: AppConfiguration
    var profile: IngestProfile {
        get { configuration.profiles[0] }
        set { configuration.profiles[0] = newValue }
    }

    static let stamp = Date(timeIntervalSince1970: 1_767_225_600)

    init(online: Bool = true) throws {
        let fm = FileManager.default
        root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        camera = root.appendingPathComponent("Camera", isDirectory: true)
        source = camera.appendingPathComponent("DCIM/DJI_001", isDirectory: true)
        share = root.appendingPathComponent("Share", isDirectory: true)
        queue = root.appendingPathComponent("Queue", isDirectory: true)
        store = root.appendingPathComponent("Database", isDirectory: true)
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        if online {
            try fm.createDirectory(at: share, withIntermediateDirectories: true)
        }
        database = ImportDatabase(baseURL: store)
        engine = TransferEngine(database: database)
        volume = VolumeDescriptor(mountURL: camera, volumeName: "Osmo Nano",
                                  volumeUUID: "TEST-UUID", deviceVendor: "DJI",
                                  deviceModel: "Osmo Nano", deviceProtocol: "USB", isRemovable: true)
        var rule = IngestProfile(destination: FolderReference(displayPath: share.path),
                                 folderTemplate: "", timeZoneIdentifier: "Etc/UTC", dateStrategy: .modified)
        rule.source.authorizationFolder = FolderReference(displayPath: camera.appendingPathComponent("DCIM").path)
        configuration = AppConfiguration(profiles: [rule], stagingFolder: FolderReference(displayPath: queue.path))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @discardableResult
    func clip(_ name: String = "clip.MP4", data: Data = Data("clip".utf8)) throws -> URL {
        let file = source.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        try FileManager.default.setAttributes([.modificationDate: Self.stamp], ofItemAtPath: file.path)
        return file
    }

    func importFiles() async -> [TransferEvent] {
        await engine.processVolume(volume, configuration: configuration, progress: { _ in })
    }

    func resume() async -> [TransferEvent] {
        await engine.flushStaging(configuration: configuration, progress: { _ in })
    }

    func record(_ key: String, status: TransferStatus = .imported, bytes: Int64 = 4) -> ImportLedgerRecord {
        ImportLedgerRecord(quickKey: key, profileID: profile.id, sourceRelativePath: "DCIM/DJI_001/\(key)",
                           sourceByteCount: bytes, sourceModifiedAt: Self.stamp, contentSHA256: "",
                           destinationIdentity: share.path, destinationRelativePath: key, status: status,
                           mediaTimeZoneIdentifier: profile.timeZoneIdentifier, updatedAt: Self.stamp)
    }
}

final class Recorder<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T] = []
    func add(_ value: T) { lock.withLock { storage.append(value) } }
    var values: [T] { lock.withLock { storage } }
}
