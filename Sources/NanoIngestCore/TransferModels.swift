import Foundation

public enum TransferStatus: String, Codable, CaseIterable, Sendable {
    case imported
    case staged
    case skipped
    case failed
}

/// A cleanup result belongs to a camera file, even if several import rules
/// produced copies. Only a successful unlink is counted as removal.
public enum SourceRemoval: String, Codable, Sendable { case removed, failed }

public struct TransferEvent: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var profileID: UUID
    public var profileName: String
    public var sourceDeviceName: String
    public var sourcePath: String
    public var destinationPath: String
    public var byteCount: Int64
    public var status: TransferStatus
    public var message: String
    public var mediaDate: Date?
    public var mediaTimeZoneIdentifier: String
    public var isRequestedRetry: Bool
    public var sourceRemoval: SourceRemoval?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        profileID: UUID,
        profileName: String,
        sourceDeviceName: String = "",
        sourcePath: String,
        destinationPath: String,
        byteCount: Int64,
        status: TransferStatus,
        message: String,
        mediaDate: Date? = nil,
        mediaTimeZoneIdentifier: String = TimeZone.current.identifier,
        isRequestedRetry: Bool = false
    ) {
        self.id = id
        self.timestamp = timestamp
        self.profileID = profileID
        self.profileName = profileName
        self.sourceDeviceName = sourceDeviceName
        self.sourcePath = sourcePath
        self.destinationPath = destinationPath
        self.byteCount = byteCount
        self.status = status
        self.message = message
        self.mediaDate = mediaDate
        self.mediaTimeZoneIdentifier = mediaTimeZoneIdentifier
        self.isRequestedRetry = isRequestedRetry
    }
}

/// Evidence about the stored copy at the time of the operation. A missing
/// check means unknown. The input checksum alone cannot establish a read-back.
public enum CopyCheck: String, Codable, Sendable {
    case sha256, size, unchecked, identical, nameOnly
}

public struct ImportLedgerRecord: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var quickKey: String
    public var profileID: UUID
    public var sourceDeviceName: String
    public var sourceRelativePath: String
    public var sourceByteCount: Int64
    public var sourceModifiedAt: Date
    public var contentSHA256: String
    public var copyCheck: CopyCheck?
    public var destinationIdentity: String
    public var destinationRelativePath: String
    public var stagedRelativePath: String
    public var status: TransferStatus
    public var retryRequestedAt: Date?
    public var mediaDate: Date?
    public var mediaTimeZoneIdentifier: String
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        quickKey: String,
        profileID: UUID,
        sourceDeviceName: String = "",
        sourceRelativePath: String,
        sourceByteCount: Int64,
        sourceModifiedAt: Date,
        contentSHA256: String,
        copyCheck: CopyCheck? = nil,
        destinationIdentity: String,
        destinationRelativePath: String,
        stagedRelativePath: String = "",
        status: TransferStatus,
        retryRequestedAt: Date? = nil,
        mediaDate: Date? = nil,
        mediaTimeZoneIdentifier: String = TimeZone.current.identifier,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.quickKey = quickKey
        self.profileID = profileID
        self.sourceDeviceName = sourceDeviceName
        self.sourceRelativePath = sourceRelativePath
        self.sourceByteCount = sourceByteCount
        self.sourceModifiedAt = sourceModifiedAt
        self.contentSHA256 = contentSHA256
        self.copyCheck = copyCheck
        self.destinationIdentity = destinationIdentity
        self.destinationRelativePath = destinationRelativePath
        self.stagedRelativePath = stagedRelativePath
        self.status = status
        self.retryRequestedAt = retryRequestedAt
        self.mediaDate = mediaDate
        self.mediaTimeZoneIdentifier = mediaTimeZoneIdentifier
        self.updatedAt = updatedAt
    }
}

public struct TransferStartContext: Sendable, Equatable {
    public let profileID: UUID
    public let profileName: String
    public let sourceDeviceName: String
    public let sourcePath: String
    public let filename: String
    public let byteCount: Int64
    public let isRequestedRetry: Bool
    public let pendingFileCount: Int

    public init(
        profileID: UUID,
        profileName: String,
        sourceDeviceName: String = "",
        sourcePath: String,
        filename: String,
        byteCount: Int64,
        isRequestedRetry: Bool = false,
        pendingFileCount: Int = 1
    ) {
        self.profileID = profileID
        self.profileName = profileName
        self.sourceDeviceName = sourceDeviceName
        self.sourcePath = sourcePath
        self.filename = filename
        self.byteCount = byteCount
        self.isRequestedRetry = isRequestedRetry
        self.pendingFileCount = pendingFileCount
    }
}

public struct TransferProgress: Hashable, Sendable {
    public var profileName: String
    public var filename: String
    public var completedBytes: Int64
    public var totalBytes: Int64
    public var profileID: UUID?
    public var writingToQueue: Bool
    /// Set while reading the destination back. Written bytes remain monotonic.
    public var readBackBytes: Int64?
    /// The check selected for this write, including mandatory read-back on destructive operations.
    public var verification: VerificationMode?
    /// No absolute path or private queue slot is included.
    public var destinationSubfolder: String = ""

    public init(
        profileName: String,
        filename: String,
        completedBytes: Int64,
        totalBytes: Int64,
        profileID: UUID? = nil,
        writingToQueue: Bool = false,
        readBackBytes: Int64? = nil,
        verification: VerificationMode? = nil
    ) {
        self.profileName = profileName
        self.filename = filename
        self.completedBytes = completedBytes
        self.totalBytes = totalBytes
        self.profileID = profileID
        self.writingToQueue = writingToQueue
        self.readBackBytes = readBackBytes
        self.verification = verification
    }
}

public enum NanoIngestError: LocalizedError {
    case missingConfiguration(String)
    case invalidTemplate(String)
    case destinationUnavailable(String)
    case stagingLimitExceeded
    case verificationFailed(String)
    case unsupportedSource(String)

    public var errorDescription: String? {
        switch self {
        case .missingConfiguration(let message): return message
        case .invalidTemplate(let message): return String(localized: "模板无效：\(message)")
        case .destinationUnavailable(let message): return String(localized: "目标不可用：\(message)")
        case .stagingLimitExceeded: return String(localized: "本地待传区已达到容量上限")
        case .verificationFailed(let message): return String(localized: "完整性校验失败：\(message)")
        case .unsupportedSource(let message): return String(localized: "来源无效：\(message)")
        }
    }
}
