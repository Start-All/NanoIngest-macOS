import Foundation
import NanoIngestCore

/// Keep bookmark resolution and network volume metadata off the UI thread.
actor NetworkShares {
    func suggestedShare(in profiles: [IngestProfile]) -> SMBShare? {
        for profile in profiles where profile.enabled && profile.destination.isConfigured {
            if let value = mountedDestination(profile.destination) { return value }
        }
        return nil
    }

    func contains(_ share: SMBShare, profiles: [IngestProfile]) -> Bool {
        let keys: [URLResourceKey] = [.volumeIsLocalKey, .volumeURLForRemountingKey]
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                            options: [.skipHiddenVolumes]) ?? []
        if volumes.contains(where: { address(of: $0) == share }) { return true }
        // Finder can remount a chosen share using an alias. A reachable selection
        // with the same share name is sufficient to avoid a second Finder prompt.
        return profiles.contains {
            guard $0.enabled, let mounted = mountedDestination($0.destination) else { return false }
            return mounted.share.caseInsensitiveCompare(share.share) == .orderedSame
        }
    }

    private func mountedDestination(_ reference: FolderReference) -> SMBShare? {
        guard reference.isConfigured, let url = try? reference.resolvedURL() else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return address(of: url)
    }

    private func address(of url: URL) -> SMBShare? {
        guard let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .volumeURLForRemountingKey]),
              values.volumeIsLocal == false, let remount = values.volumeURLForRemounting,
              remount.scheme?.lowercased() == "smb" else { return nil }
        return SMBShare(remount.absoluteString)
    }
}
