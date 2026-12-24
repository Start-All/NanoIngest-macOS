import Foundation

/// A rule ID alone is not a delivery address. An edited or restored profile can
/// have the same identifier and point at an entirely different share.
extension IngestProfile {
    func accepts(_ queued: ImportLedgerRecord) -> Bool {
        id == queued.profileID && destination.isConfigured && destination.identity == queued.destinationIdentity
    }
}

extension FolderReference {
    /// The bookmark in a restored settings file may point at another directory
    /// despite carrying the same display path as a pending delivery.
    func identifies(_ location: URL) -> Bool {
        guard bookmarkData != nil else { return true }
        guard identity.hasPrefix("/"), !identity.contains("\0") else { return false }
        let expected = URL(fileURLWithPath: identity, isDirectory: true).standardizedFileURL
        return expected.path == location.standardizedFileURL.path
            || expected.resolvingSymlinksInPath().path == location.resolvingSymlinksInPath().path
    }
}

public enum QueueRouteError: LocalizedError {
    case destination, queue

    public var errorDescription: String? {
        switch self {
        case .destination:
            return String(localized: "待传文件的目标已更改。请重新选择原目标文件夹后再补传。")
        case .queue:
            return String(localized: "仍有待传文件。请先完成补传，或重新授权原待传文件夹。")
        }
    }
}

extension AppConfiguration {
    /// Check the pending subset before installing settings. Renewing a bookmark
    /// for the same folder is fine. Unrelated rules can still be edited.
    public func validateQueue(_ records: [ImportLedgerRecord], previousFolder: FolderReference?) throws {
        let destinations = Dictionary(profiles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for record in records where record.status == .staged {
            if let previousFolder, previousFolder.identity != stagingFolder.identity { throw QueueRouteError.queue }
            guard destinations[record.profileID]?.accepts(record) == true else { throw QueueRouteError.destination }
        }
    }
}
