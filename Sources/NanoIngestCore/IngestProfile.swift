import Foundation

public struct SourceMatcher: Codable, Hashable, Sendable {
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

    public init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        volumeName = try fields.decodeIfPresent(String.self, forKey: .volumeName) ?? volumeName
        volumeUUID = try fields.decodeIfPresent(String.self, forKey: .volumeUUID) ?? volumeUUID
        deviceVendor = try fields.decodeIfPresent(String.self, forKey: .deviceVendor) ?? deviceVendor
        deviceModel = try fields.decodeIfPresent(String.self, forKey: .deviceModel) ?? deviceModel
        requireRemovable = try fields.decodeIfPresent(Bool.self, forKey: .requireRemovable) ?? requireRemovable
        requireUSB = try fields.decodeIfPresent(Bool.self, forKey: .requireUSB) ?? requireUSB
        authorizationFolder = try fields.decodeIfPresent(FolderReference.self, forKey: .authorizationFolder) ?? authorizationFolder
        relativeFolders = try fields.decodeIfPresent([String].self, forKey: .relativeFolders) ?? relativeFolders
        fileExtensions = try fields.decodeIfPresent([String].self, forKey: .fileExtensions) ?? fileExtensions
    }
}

public struct IngestProfile: Codable, Identifiable, Hashable, Sendable {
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

    public init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decodeIfPresent(UUID.self, forKey: .id) ?? id
        name = try fields.decodeIfPresent(String.self, forKey: .name) ?? name
        enabled = try fields.decodeIfPresent(Bool.self, forKey: .enabled) ?? enabled
        source = try fields.decodeIfPresent(SourceMatcher.self, forKey: .source) ?? source
        destination = try fields.decodeIfPresent(FolderReference.self, forKey: .destination) ?? destination
        folderTemplate = try fields.decodeIfPresent(String.self, forKey: .folderTemplate) ?? folderTemplate
        filenameTemplate = try fields.decodeIfPresent(String.self, forKey: .filenameTemplate) ?? filenameTemplate
        timeZoneIdentifier = try fields.decodeIfPresent(String.self, forKey: .timeZoneIdentifier) ?? timeZoneIdentifier
        dateStrategy = try fields.decodeIfPresent(FileDateStrategy.self, forKey: .dateStrategy) ?? dateStrategy
        transferMode = try fields.decodeIfPresent(TransferMode.self, forKey: .transferMode) ?? transferMode
        verification = try fields.decodeIfPresent(VerificationMode.self, forKey: .verification) ?? verification
        conflictPolicy = try fields.decodeIfPresent(ConflictPolicy.self, forKey: .conflictPolicy) ?? conflictPolicy
        autoEject = try fields.decodeIfPresent(Bool.self, forKey: .autoEject) ?? autoEject
        autoEjectWhenNoMedia = try fields.decodeIfPresent(Bool.self, forKey: .autoEjectWhenNoMedia) ?? autoEjectWhenNoMedia
        deleteSourceAfterVerifiedImport = try fields.decodeIfPresent(Bool.self, forKey: .deleteSourceAfterVerifiedImport) ?? deleteSourceAfterVerifiedImport
    }
}
