import Foundation
import NanoIngestCore

/// Keep bookmark resolution and network volume metadata off the UI thread.
actor NetworkShares {
    enum ConnectionStatus: Sendable { case mounted, unmounted, unnecessary }

    private let mountedShares: @Sendable () -> [SMBShare]

    init(mountedShares: @escaping @Sendable () -> [SMBShare] = {
        let keys: [URLResourceKey] = [.volumeIsLocalKey, .volumeURLForRemountingKey]
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                            options: [.skipHiddenVolumes]) ?? []
        return volumes.compactMap(NetworkShares.address)
    }) {
        self.mountedShares = mountedShares
    }

    func suggestedShare(in profiles: [IngestProfile]) -> SMBShare? {
        for profile in profiles where profile.enabled && profile.destination.isConfigured {
            if let value = mountedDestination(profile.destination) { return value }
        }
        return nil
    }

    func connectionStatus(_ share: SMBShare, profiles: [IngestProfile], manual: Bool) -> ConnectionStatus {
        let targets = profiles.filter { $0.enabled && $0.destination.isConfigured }.map(\.destination)
        guard manual || !targets.isEmpty else { return .unnecessary }
        // A share name alone cannot identify a mount on a different host or port.
        if mountedShares().contains(share) || targets.contains(where: { mountedDestination($0) == share }) {
            return .mounted
        }
        // Reachable aliases do not need an automatic reconnect. Permission errors
        // on an existing folder are not fixed by opening another Finder dialog.
        if manual || targets.contains(where: { (try? $0.writableDestination()) == false }) {
            return .unmounted
        }
        return .unnecessary
    }

    private func mountedDestination(_ reference: FolderReference) -> SMBShare? {
        guard reference.isConfigured, let url = try? reference.resolvedURL() else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return Self.address(of: url)
    }

    private static func address(of url: URL) -> SMBShare? {
        guard let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .volumeURLForRemountingKey]),
              values.volumeIsLocal == false, let remount = values.volumeURLForRemounting,
              remount.scheme?.lowercased() == "smb" else { return nil }
        return SMBShare(remount.absoluteString)
    }
}
