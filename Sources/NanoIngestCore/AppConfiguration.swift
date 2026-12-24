import Foundation

/// Retained for round-tripping settings from the original two-layout interface.
public enum InterfaceMode: String, Codable, CaseIterable, Identifiable, Sendable {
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

    public init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try fields.decodeIfPresent(Bool.self, forKey: .enabled) ?? enabled
        botToken = try fields.decodeIfPresent(String.self, forKey: .botToken) ?? botToken
        chatID = try fields.decodeIfPresent(String.self, forKey: .chatID) ?? chatID
        notifyOnDeviceConnected = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnDeviceConnected) ?? notifyOnDeviceConnected
        notifyOnStart = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnStart) ?? notifyOnStart
        notifyOnSuccess = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnSuccess) ?? notifyOnSuccess
        notifyOnStaged = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnStaged) ?? notifyOnStaged
        notifyOnFailure = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnFailure) ?? notifyOnFailure
        notifyOnStagingFlush = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnStagingFlush) ?? notifyOnStagingFlush
        notifyOnSafeEject = try fields.decodeIfPresent(Bool.self, forKey: .notifyOnSafeEject) ?? notifyOnSafeEject
    }
}

public struct AppConfiguration: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var interfaceMode: InterfaceMode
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
        importOnConnect: Bool = true,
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
        self.importOnConnect = importOnConnect
        self.launchAtLogin = launchAtLogin
        self.telegram = telegram
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        // Legacy files used advanced controls and notifications by default.
        schemaVersion = try fields.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        interfaceMode = try fields.decodeIfPresent(InterfaceMode.self, forKey: .interfaceMode) ?? .advanced
        profiles = try fields.decodeIfPresent([IngestProfile].self, forKey: .profiles) ?? profiles
        stagingFolder = try fields.decodeIfPresent(FolderReference.self, forKey: .stagingFolder) ?? stagingFolder
        stagingLimitGB = try fields.decodeIfPresent(Int.self, forKey: .stagingLimitGB) ?? stagingLimitGB
        autoConnectSMB = try fields.decodeIfPresent(Bool.self, forKey: .autoConnectSMB) ?? autoConnectSMB
        smbURL = try fields.decodeIfPresent(String.self, forKey: .smbURL) ?? smbURL
        bonjourServiceName = try fields.decodeIfPresent(String.self, forKey: .bonjourServiceName) ?? bonjourServiceName
        notificationsEnabled = try fields.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        importOnConnect = try fields.decodeIfPresent(Bool.self, forKey: .importOnConnect) ?? importOnConnect
        launchAtLogin = try fields.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? launchAtLogin
        telegram = try fields.decodeIfPresent(TelegramSettings.self, forKey: .telegram) ?? telegram
        if profiles.isEmpty { profiles = [IngestProfile()] }
        guard Set(profiles.map(\.id)).count == profiles.count else {
            throw DecodingError.dataCorruptedError(forKey: .profiles, in: fields,
                                                   debugDescription: "Duplicate profile identifiers")
        }
        schemaVersion = max(schemaVersion, 4)
    }
}
