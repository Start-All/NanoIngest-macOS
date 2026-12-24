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
}
