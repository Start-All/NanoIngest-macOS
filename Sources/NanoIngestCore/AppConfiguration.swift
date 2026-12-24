import Foundation

public struct TelegramSettings: Codable, Hashable, Sendable {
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
}

public struct AppConfiguration: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 4

    public var schemaVersion: Int
    public var profiles: [IngestProfile]
    public var stagingFolder: FolderReference
    public var stagingLimitGB: Int
    public var autoConnectSMB: Bool
    public var smbURL: String
    public var bonjourServiceName: String
    public var notificationsEnabled: Bool
    /// Automatic camera checks can pause without blocking delivery of staged files.
    public var importOnConnect: Bool
    public var launchAtLogin: Bool
    public var telegram: TelegramSettings

    public init(
        schemaVersion: Int = AppConfiguration.currentSchemaVersion,
        profiles: [IngestProfile] = [IngestProfile()],
        stagingFolder: FolderReference = FolderReference(
            displayPath: "~/Movies/NanoIngestQueue"
        ),
        stagingLimitGB: Int = 100,
        autoConnectSMB: Bool = false,
        smbURL: String = "",
        bonjourServiceName: String = "",
        notificationsEnabled: Bool = false,
        importOnConnect: Bool = true,
        launchAtLogin: Bool = false,
        telegram: TelegramSettings = TelegramSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.profiles = profiles
        self.stagingFolder = stagingFolder
        self.stagingLimitGB = stagingLimitGB
        self.autoConnectSMB = autoConnectSMB
        self.smbURL = smbURL
        self.bonjourServiceName = bonjourServiceName
        self.notificationsEnabled = notificationsEnabled
        self.importOnConnect = importOnConnect
        self.launchAtLogin = launchAtLogin
        self.telegram = telegram
    }

    var isValidForStorage: Bool {
        schemaVersion == Self.currentSchemaVersion && stagingLimitGB >= 0
            && !profiles.isEmpty && Set(profiles.map(\.id)).count == profiles.count
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try fields.decode(Int.self, forKey: .schemaVersion)
        profiles = try fields.decode([IngestProfile].self, forKey: .profiles)
        stagingFolder = try fields.decode(FolderReference.self, forKey: .stagingFolder)
        stagingLimitGB = try fields.decode(Int.self, forKey: .stagingLimitGB)
        autoConnectSMB = try fields.decode(Bool.self, forKey: .autoConnectSMB)
        smbURL = try fields.decode(String.self, forKey: .smbURL)
        bonjourServiceName = try fields.decode(String.self, forKey: .bonjourServiceName)
        notificationsEnabled = try fields.decode(Bool.self, forKey: .notificationsEnabled)
        importOnConnect = try fields.decode(Bool.self, forKey: .importOnConnect)
        launchAtLogin = try fields.decode(Bool.self, forKey: .launchAtLogin)
        telegram = try fields.decode(TelegramSettings.self, forKey: .telegram)
        guard isValidForStorage else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid or unsupported settings"))
        }
    }
}
