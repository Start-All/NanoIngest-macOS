import Foundation

public enum VerificationMode: String, Codable, CaseIterable, Identifiable {
    case none
    case size
    case sha256

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return String(localized: "不额外校验")
        case .size: return String(localized: "检查文件大小")
        case .sha256: return String(localized: "SHA-256 完整校验")
        }
    }
}

public enum ConflictPolicy: String, Codable, CaseIterable, Identifiable {
    case rename
    case skip
    case replace

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rename: return String(localized: "内容不同则自动编号")
        case .skip: return String(localized: "跳过已存在文件")
        case .replace: return String(localized: "校验后替换")
        }
    }
}

public enum TransferMode: String, Codable, CaseIterable, Identifiable {
    case directWithStaging
    case alwaysStage
    case directOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .directWithStaging: return String(localized: "NAS 在线时直传，否则暂存")
        case .alwaysStage: return String(localized: "总是先暂存，再传 NAS")
        case .directOnly: return String(localized: "只直传，不使用暂存")
        }
    }
}

public enum FileDateStrategy: String, Codable, CaseIterable, Identifiable {
    case mediaThenCreated
    case createdThenModified
    case modified

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mediaThenCreated: return String(localized: "媒体拍摄时间优先")
        case .createdThenModified: return String(localized: "文件创建时间优先")
        case .modified: return String(localized: "文件修改时间")
        }
    }
}

public enum InterfaceMode: String, Codable, CaseIterable, Identifiable {
    case simple
    case advanced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .simple: return String(localized: "简单")
        case .advanced: return String(localized: "高级")
        }
    }
}

public struct TelegramSettings: Codable, Hashable {
    public var enabled: Bool
    public var botToken: String
    public var chatID: String
    public var notifyOnDeviceConnected: Bool
    public var notifyOnStart: Bool
    public var notifyOnSuccess: Bool
    public var notifyOnStaged: Bool
    public var notifyOnFailure: Bool
    public var notifyOnStagingFlush: Bool
    public var notifyOnSafeEject: Bool

    public init(
        enabled: Bool = false,
        botToken: String = "",
        chatID: String = "",
        notifyOnDeviceConnected: Bool = true,
        notifyOnStart: Bool = true,
        notifyOnSuccess: Bool = true,
        notifyOnStaged: Bool = true,
        notifyOnFailure: Bool = true,
        notifyOnStagingFlush: Bool = true,
        notifyOnSafeEject: Bool = true
    ) {
        self.enabled = enabled
        self.botToken = botToken
        self.chatID = chatID
        self.notifyOnDeviceConnected = notifyOnDeviceConnected
        self.notifyOnStart = notifyOnStart
        self.notifyOnSuccess = notifyOnSuccess
        self.notifyOnStaged = notifyOnStaged
        self.notifyOnFailure = notifyOnFailure
        self.notifyOnStagingFlush = notifyOnStagingFlush
        self.notifyOnSafeEject = notifyOnSafeEject
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case botToken
        case chatID
        case notifyOnDeviceConnected
        case notifyOnStart
        case notifyOnSuccess
        case notifyOnStaged
        case notifyOnFailure
        case notifyOnStagingFlush
        case notifyOnSafeEject
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .enabled
        ) ?? false
        botToken = try container.decodeIfPresent(
            String.self,
            forKey: .botToken
        ) ?? ""
        chatID = try container.decodeIfPresent(
            String.self,
            forKey: .chatID
        ) ?? ""
        notifyOnDeviceConnected = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnDeviceConnected
        ) ?? true
        notifyOnStart = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnStart
        ) ?? true
        notifyOnSuccess = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnSuccess
        ) ?? true
        notifyOnStaged = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnStaged
        ) ?? true
        notifyOnFailure = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnFailure
        ) ?? true
        notifyOnStagingFlush = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnStagingFlush
        ) ?? true
        notifyOnSafeEject = try container.decodeIfPresent(
            Bool.self,
            forKey: .notifyOnSafeEject
        ) ?? true
    }
}

public struct FolderReference: Codable, Hashable {
    public var displayPath: String
    public var bookmarkData: Data?

    public init(displayPath: String = "", bookmarkData: Data? = nil) {
        self.displayPath = displayPath
        self.bookmarkData = bookmarkData
    }

    public var isConfigured: Bool {
        !displayPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bookmarkData != nil
    }

    public func resolve() throws -> FolderResolution {
        if let bookmarkData {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope, .withoutMounting, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            return FolderResolution(
                url: url.standardizedFileURL,
                isStale: isStale
            )
        }

        let expanded = NSString(string: displayPath).expandingTildeInPath
        guard expanded.hasPrefix("/"), !expanded.contains("\0") else {
            throw NanoIngestError.missingConfiguration(String(localized: "尚未选择文件夹"))
        }
        return FolderResolution(
            url: URL(
                fileURLWithPath: expanded,
                isDirectory: true
            ).standardizedFileURL,
            isStale: false
        )
    }

    public func resolvedURL() throws -> URL {
        try resolve().url
    }

    public static func make(from url: URL) throws -> FolderReference {
        let standardized = url.standardizedFileURL
        let bookmark = try standardized.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        return FolderReference(displayPath: standardized.path, bookmarkData: bookmark)
    }
}

public struct FolderResolution: Hashable {
    public var url: URL
    public var isStale: Bool

    public init(url: URL, isStale: Bool) {
        self.url = url
        self.isStale = isStale
    }
}

public struct SourceMatcher: Codable, Hashable {
    public var volumeName: String
    public var volumeUUID: String
    public var deviceVendor: String
    public var deviceModel: String
    public var requireRemovable: Bool
    public var requireUSB: Bool
    public var authorizationFolder: FolderReference
    public var relativeFolders: [String]
    public var fileExtensions: [String]

    public init(
        volumeName: String = "Osmo Nano",
        volumeUUID: String = "",
        deviceVendor: String = "",
        deviceModel: String = "",
        requireRemovable: Bool = true,
        requireUSB: Bool = false,
        authorizationFolder: FolderReference = FolderReference(),
        relativeFolders: [String] = ["DJI_001"],
        fileExtensions: [String] = ["mp4", "mov"]
    ) {
        self.volumeName = volumeName
        self.volumeUUID = volumeUUID
        self.deviceVendor = deviceVendor
        self.deviceModel = deviceModel
        self.requireRemovable = requireRemovable
        self.requireUSB = requireUSB
        self.authorizationFolder = authorizationFolder
        self.relativeFolders = relativeFolders
        self.fileExtensions = fileExtensions
    }
}

public struct IngestProfile: Codable, Identifiable, Hashable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    public var source: SourceMatcher
    public var destination: FolderReference
    public var folderTemplate: String
    public var filenameTemplate: String
    public var timeZoneIdentifier: String
    public var dateStrategy: FileDateStrategy
    public var transferMode: TransferMode
    public var verification: VerificationMode
    public var conflictPolicy: ConflictPolicy
    public var autoEject: Bool
    public var autoEjectWhenNoMedia: Bool
    public var deleteSourceAfterVerifiedImport: Bool

    public init(
        id: UUID = UUID(),
        name: String = "Osmo Nano",
        enabled: Bool = true,
        source: SourceMatcher = SourceMatcher(),
        destination: FolderReference = FolderReference(),
        folderTemplate: String = "{yyyy}/{yyyy-MM-dd}",
        filenameTemplate: String = "{originalName}",
        timeZoneIdentifier: String = TimeZone.current.identifier,
        dateStrategy: FileDateStrategy = .mediaThenCreated,
        transferMode: TransferMode = .directWithStaging,
        verification: VerificationMode = .sha256,
        conflictPolicy: ConflictPolicy = .rename,
        autoEject: Bool = false,
        autoEjectWhenNoMedia: Bool = false,
        deleteSourceAfterVerifiedImport: Bool = false
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.source = source
        self.destination = destination
        self.folderTemplate = folderTemplate
        self.filenameTemplate = filenameTemplate
        self.timeZoneIdentifier = timeZoneIdentifier
        self.dateStrategy = dateStrategy
        self.transferMode = transferMode
        self.verification = verification
        self.conflictPolicy = conflictPolicy
        self.autoEject = autoEject
        self.autoEjectWhenNoMedia = autoEjectWhenNoMedia
        self.deleteSourceAfterVerifiedImport = deleteSourceAfterVerifiedImport
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case enabled
        case source
        case destination
        case folderTemplate
        case filenameTemplate
        case timeZoneIdentifier
        case dateStrategy
        case transferMode
        case verification
        case conflictPolicy
        case autoEject
        case autoEjectWhenNoMedia
        case deleteSourceAfterVerifiedImport
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(
            String.self,
            forKey: .name
        ) ?? "Osmo Nano"
        enabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .enabled
        ) ?? true
        source = try container.decodeIfPresent(
            SourceMatcher.self,
            forKey: .source
        ) ?? SourceMatcher()
        destination = try container.decodeIfPresent(
            FolderReference.self,
            forKey: .destination
        ) ?? FolderReference()
        folderTemplate = try container.decodeIfPresent(
            String.self,
            forKey: .folderTemplate
        ) ?? "{yyyy}/{yyyy-MM-dd}"
        filenameTemplate = try container.decodeIfPresent(
            String.self,
            forKey: .filenameTemplate
        ) ?? "{originalName}"
        timeZoneIdentifier = try container.decodeIfPresent(
            String.self,
            forKey: .timeZoneIdentifier
        ) ?? TimeZone.current.identifier
        dateStrategy = try container.decodeIfPresent(
            FileDateStrategy.self,
            forKey: .dateStrategy
        ) ?? .mediaThenCreated
        transferMode = try container.decodeIfPresent(
            TransferMode.self,
            forKey: .transferMode
        ) ?? .directWithStaging
        verification = try container.decodeIfPresent(
            VerificationMode.self,
            forKey: .verification
        ) ?? .sha256
        conflictPolicy = try container.decodeIfPresent(
            ConflictPolicy.self,
            forKey: .conflictPolicy
        ) ?? .rename
        autoEject = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoEject
        ) ?? false
        autoEjectWhenNoMedia = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoEjectWhenNoMedia
        ) ?? false
        deleteSourceAfterVerifiedImport = try container.decodeIfPresent(
            Bool.self,
            forKey: .deleteSourceAfterVerifiedImport
        ) ?? false
    }
}

public struct AppConfiguration: Codable, Hashable {
    public var schemaVersion: Int
    public var interfaceMode: InterfaceMode
    public var profiles: [IngestProfile]
    public var stagingFolder: FolderReference
    public var stagingLimitGB: Int
    public var autoConnectSMB: Bool
    public var smbURL: String
    public var bonjourServiceName: String
    public var notificationsEnabled: Bool
    public var launchAtLogin: Bool
    public var telegram: TelegramSettings

    public init(
        schemaVersion: Int = 4,
        interfaceMode: InterfaceMode = .simple,
        profiles: [IngestProfile] = [IngestProfile()],
        stagingFolder: FolderReference = FolderReference(
            displayPath: "~/Movies/NanoIngestQueue"
        ),
        stagingLimitGB: Int = 100,
        autoConnectSMB: Bool = false,
        smbURL: String = "",
        bonjourServiceName: String = "",
        notificationsEnabled: Bool = false,
        launchAtLogin: Bool = false,
        telegram: TelegramSettings = TelegramSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.interfaceMode = interfaceMode
        self.profiles = profiles
        self.stagingFolder = stagingFolder
        self.stagingLimitGB = stagingLimitGB
        self.autoConnectSMB = autoConnectSMB
        self.smbURL = smbURL
        self.bonjourServiceName = bonjourServiceName
        self.notificationsEnabled = notificationsEnabled
        self.launchAtLogin = launchAtLogin
        self.telegram = telegram
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case interfaceMode
        case profiles
        case stagingFolder
        case stagingLimitGB
        case autoConnectSMB
        case smbURL
        case bonjourServiceName
        case notificationsEnabled
        case launchAtLogin
        case telegram
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(
            Int.self,
            forKey: .schemaVersion
        ) ?? 1
        // Existing v1 users keep the full interface until they choose simple mode.
        interfaceMode = try container.decodeIfPresent(
            InterfaceMode.self,
            forKey: .interfaceMode
        ) ?? .advanced
        profiles = try container.decodeIfPresent(
            [IngestProfile].self,
            forKey: .profiles
        ) ?? [IngestProfile()]
        if profiles.isEmpty {
            profiles = [IngestProfile()]
        }
        stagingFolder = try container.decodeIfPresent(
            FolderReference.self,
            forKey: .stagingFolder
        ) ?? FolderReference(displayPath: "~/Movies/NanoIngestQueue")
        stagingLimitGB = try container.decodeIfPresent(
            Int.self,
            forKey: .stagingLimitGB
        ) ?? 100
        autoConnectSMB = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoConnectSMB
        ) ?? false
        smbURL = try container.decodeIfPresent(
            String.self,
            forKey: .smbURL
        ) ?? ""
        bonjourServiceName = try container.decodeIfPresent(
            String.self,
            forKey: .bonjourServiceName
        ) ?? ""
        notificationsEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .notificationsEnabled
        ) ?? true
        launchAtLogin = try container.decodeIfPresent(
            Bool.self,
            forKey: .launchAtLogin
        ) ?? false
        telegram = try container.decodeIfPresent(
            TelegramSettings.self,
            forKey: .telegram
        ) ?? TelegramSettings()
        schemaVersion = max(schemaVersion, 4)
    }
}

public struct VolumeDescriptor: Codable, Hashable, Identifiable {
    public var id: String { mountURL.path }
    public var mountURL: URL
    public var volumeName: String
    public var volumeUUID: String
    public var deviceVendor: String
    public var deviceModel: String
    public var deviceProtocol: String
    public var isRemovable: Bool?
    public var isNetwork: Bool

    public init(
        mountURL: URL,
        volumeName: String = "",
        volumeUUID: String = "",
        deviceVendor: String = "",
        deviceModel: String = "",
        deviceProtocol: String = "",
        isRemovable: Bool? = nil,
        isNetwork: Bool = false
    ) {
        self.mountURL = mountURL
        self.volumeName = volumeName
        self.volumeUUID = volumeUUID
        self.deviceVendor = deviceVendor
        self.deviceModel = deviceModel
        self.deviceProtocol = deviceProtocol
        self.isRemovable = isRemovable
        self.isNetwork = isNetwork
    }
}

public struct MountEventDeduplicator: Sendable {
    private var emittedMountPaths = Set<String>()

    public init() {}

    public mutating func shouldEmit(_ descriptor: VolumeDescriptor) -> Bool {
        let path = descriptor.mountURL.standardizedFileURL.path
        let name = descriptor.volumeName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !path.isEmpty, !name.isEmpty else { return false }
        return emittedMountPaths.insert(path).inserted
    }

    public mutating func remove(_ mountURL: URL) {
        emittedMountPaths.remove(mountURL.standardizedFileURL.path)
    }

    public mutating func reset() {
        emittedMountPaths.removeAll()
    }
}

public struct OneShotStartGate: Sendable {
    private var hasStarted = false

    public init() {}

    public mutating func beginIfNeeded() -> Bool {
        guard !hasStarted else { return false }
        hasStarted = true
        return true
    }

    public mutating func reset() {
        hasStarted = false
    }
}

public enum TransferStatus: String, Codable, CaseIterable {
    case imported
    case staged
    case skipped
    case failed
}

public struct TransferEvent: Codable, Identifiable, Hashable {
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

public struct ImportLedgerRecord: Codable, Identifiable, Hashable {
    public var id: UUID
    public var quickKey: String
    public var profileID: UUID
    public var sourceDeviceName: String
    public var sourceRelativePath: String
    public var sourceByteCount: Int64
    public var sourceModifiedAt: Date
    public var contentSHA256: String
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

public struct TransferProgress: Hashable {
    public var profileName: String
    public var filename: String
    public var completedBytes: Int64
    public var totalBytes: Int64

    public init(
        profileName: String,
        filename: String,
        completedBytes: Int64,
        totalBytes: Int64
    ) {
        self.profileName = profileName
        self.filename = filename
        self.completedBytes = completedBytes
        self.totalBytes = totalBytes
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
