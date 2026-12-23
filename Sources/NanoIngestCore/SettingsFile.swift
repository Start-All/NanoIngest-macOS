import Foundation

/// A missing file is a first run. Malformed settings must remain recoverable
/// instead of being replaced with defaults by the next background save.
public struct SettingsFile: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public func load() throws -> AppConfiguration {
        do {
            return try read()
        } catch CocoaError.fileReadNoSuchFile {
            return AppConfiguration()
        }
    }

    public func read() throws -> AppConfiguration {
        let data = try Data(contentsOf: url)
        var settings = try JSONDecoder().decode(AppConfiguration.self, from: data)
        guard settings.schemaVersion <= AppConfiguration().schemaVersion else {
            throw CocoaError(.coderReadCorrupt)
        }
        settings.smbURL = SMBShare(settings.smbURL)?.url.absoluteString ?? ""
        return settings
    }

    public func save(_ settings: AppConfiguration) throws {
        try write(settings, includeTelegram: true)
    }

    public func export(_ settings: AppConfiguration, includeTelegram: Bool = false) throws {
        try write(settings, includeTelegram: includeTelegram)
    }

    private func write(_ settings: AppConfiguration, includeTelegram: Bool) throws {
        var value = settings
        value.smbURL = SMBShare(value.smbURL)?.url.absoluteString ?? ""
        if !includeTelegram {
            value.telegram.enabled = false
            value.telegram.botToken = ""
            value.telegram.chatID = ""
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try PrivateFileStore.replace(encoder.encode(value), at: url)
    }
}
