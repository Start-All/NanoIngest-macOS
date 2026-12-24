import CryptoKit
import Foundation

/// The identity is based on the *requested* path. The ledger also keeps the actual,
/// possibly numbered path, so an explicit retry updates exactly the selected file.
struct ImportPlan {
    let record: ImportLedgerRecord
    let profile: IngestProfile
    let input: MediaFile
    let stamp: FileStamp
    var retry: Bool { record.retryRequestedAt != nil }

    static func camera(_ clip: CameraClip, in root: MediaFolder, volume: VolumeDescriptor,
                       profile: IngestProfile, database: ImportDatabase) async throws -> Self? {
        let input = try root.file(clip.pathInFolder)
        let stamp = try input.stamp()
        guard stamp == clip.stamp else { throw MediaFile.changed }

        let date = profile.dateStrategy == .modified ? clip.modifiedAt
            : MediaDateReader.bestDate(for: input, strategy: profile.dateStrategy)
        let requested = try TemplateRenderer.path(for: profile, date: date, sourceURL: clip.url)
        // Field order, separator, whole-second timestamps and path spelling define the persisted ledger key.
        let fields = [profile.id.uuidString, volume.volumeUUID.isEmpty ? volume.volumeName : volume.volumeUUID,
                      clip.relativePath, String(clip.byteCount), String(Int64(clip.modifiedAt.timeIntervalSince1970)),
                      profile.destination.identity, requested]
        let key = SHA256.hash(data: Data(fields.joined(separator: "\u{001F}").utf8)).hexString
        let old = await database.record(forQuickKey: key)
        guard old?.suppressesImport != true else { return nil }
        var target = requested
        if let old, old.retryRequestedAt != nil, !old.destinationRelativePath.isEmpty {
            target = old.destinationRelativePath
        }
        _ = try MediaFolder.components(target)
        let record = ImportLedgerRecord(
            id: old?.id ?? UUID(), quickKey: key, profileID: profile.id, sourceDeviceName: volume.volumeName,
            sourceRelativePath: clip.relativePath, sourceByteCount: clip.byteCount, sourceModifiedAt: clip.modifiedAt,
            // A retry can overwrite an existing copy. A reused camera path, size and
            // whole-second timestamp alone do not identify the requested bytes.
            contentSHA256: old?.contentSHA256 ?? "", destinationIdentity: profile.destination.identity,
            destinationRelativePath: target,
            status: .imported, retryRequestedAt: old?.retryRequestedAt, mediaDate: date,
            mediaTimeZoneIdentifier: profile.timeZoneIdentifier
        )
        return Self(record: record, profile: profile, input: input, stamp: stamp)
    }

    static func queued(_ record: ImportLedgerRecord, in root: MediaFolder, profile: IngestProfile) throws -> Self {
        guard profile.accepts(record) else { throw QueueRouteError.destination }
        let input = try root.file(record.stagedRelativePath)
        let stamp = try input.stamp()
        guard stamp.size == record.sourceByteCount else {
            throw NanoIngestError.verificationFailed(String(localized: "文件大小不同"))
        }
        _ = try MediaFolder.components(record.destinationRelativePath)
        // Every staged file has a source digest, even with read-back disabled.
        // Computing it from the queued file now could bless a modified copy.
        guard !record.contentSHA256.isEmpty else {
            throw NanoIngestError.verificationFailed(String(localized: "待传记录缺少源文件的 SHA-256，已保留本地副本。"))
        }
        return Self(record: record, profile: profile, input: input, stamp: stamp)
    }

    func startContext(pending: Int) -> TransferStartContext {
        TransferStartContext(profileID: profile.id, profileName: profile.name,
            sourceDeviceName: record.sourceDeviceName, sourcePath: input.url.path, filename: input.name,
            byteCount: stamp.size, isRequestedRetry: retry, pendingFileCount: pending)
    }

    func copy(into folder: MediaFolder, queuePath: String? = nil,
              progress: @escaping TransferEngine.ProgressHandler) throws -> CopyResult {
        let target = try folder.file(queuePath ?? record.destinationRelativePath, createParents: true)
        let folderName = (record.destinationRelativePath as NSString).deletingLastPathComponent
        let transfer = FileTransaction(source: input, stamp: stamp,
                                       expectedDigest: record.contentSHA256, profile: profile) { sample in
            var update = sample
            update.destinationSubfolder = folderName
            progress(update)
        }
        return try transfer.copy(to: target, retry: retry, staging: queuePath != nil, resuming: record.status == .staged)
    }

    func finalRecord(_ result: CopyResult) -> ImportLedgerRecord {
        var updated = record
        updated.status = result.status
        updated.retryRequestedAt = nil
        updated.contentSHA256 = result.sha256
        updated.copyCheck = result.check
        updated.destinationIdentity = profile.destination.identity
        if result.action != .skippedByName { updated.stagedRelativePath = "" }
        var parts = record.destinationRelativePath.split(separator: "/").map(String.init)
        parts[parts.count - 1] = result.destination.name
        updated.destinationRelativePath = parts.joined(separator: "/")
        updated.updatedAt = Date()
        return updated
    }

    func event(_ result: CopyResult, status: TransferStatus? = nil, message: String) -> TransferEvent {
        profile.event(from: input.url.path, to: result.destination.url.path, record: record,
                      status: status ?? result.status, message: message)
    }
}

extension IngestProfile {
    func event(from source: String, to destinationPath: String? = nil, record: ImportLedgerRecord? = nil,
               device: String = "", bytes: Int64 = 0, status: TransferStatus = .failed, message: String) -> TransferEvent {
        TransferEvent(profileID: id, profileName: name, sourceDeviceName: record?.sourceDeviceName ?? device,
                      sourcePath: source, destinationPath: destinationPath ?? destination.displayPath,
                      byteCount: record?.sourceByteCount ?? bytes, status: status, message: message,
                      mediaDate: record?.mediaDate, mediaTimeZoneIdentifier: record?.mediaTimeZoneIdentifier ?? timeZoneIdentifier,
                      isRequestedRetry: record?.retryRequestedAt != nil)
    }
}
