import DiskArbitration
import Foundation
import NanoIngestCore

/// Query Finder metadata off the main actor. A separate, unscheduled DA session
/// gives mounted-volume scans access to the same device identifiers as callbacks.
actor VolumeProbe {
    private let session = DASessionCreate(kCFAllocatorDefault)
    private let keys: Set<URLResourceKey> = [
        .volumeNameKey, .volumeUUIDStringKey, .volumeIsLocalKey, .volumeIsRemovableKey
    ]

    func all() -> [VolumeDescriptor]? {
        FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys),
                                              options: [.skipHiddenVolumes])?.compactMap(describe)
    }

    func describe(_ url: URL) -> VolumeDescriptor? {
        let path = url.standardizedFileURL
        guard path.path != "/", let values = try? path.resourceValues(forKeys: keys) else { return nil }
        var details: [String: Any] = [:]
        if let session, let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, path as CFURL),
           let info = DADiskCopyDescription(disk) as? [String: Any] {
            guard (info[kDADiskDescriptionVolumePathKey as String] as? URL)?.standardizedFileURL.path == path.path
                else { return nil }
            details = info
        }
        func string(_ key: CFString, fallback: String? = nil) -> String {
            let value = VolumeDescriptionParser.string(from: details[key as String])
            return value.isEmpty ? (fallback ?? "") : value
        }
        func flag(_ key: CFString) -> Bool? { (details[key as String] as? NSNumber)?.boolValue }

        let name = string(kDADiskDescriptionVolumeNameKey, fallback: values.volumeName)
        guard !name.isEmpty else { return nil }
        return VolumeDescriptor(
            mountURL: path, volumeName: name,
            volumeUUID: string(kDADiskDescriptionVolumeUUIDKey, fallback: values.volumeUUIDString),
            deviceVendor: string(kDADiskDescriptionDeviceVendorKey),
            deviceModel: string(kDADiskDescriptionDeviceModelKey),
            deviceProtocol: string(kDADiskDescriptionDeviceProtocolKey),
            isRemovable: flag(kDADiskDescriptionMediaRemovableKey) ?? values.volumeIsRemovable,
            isNetwork: flag(kDADiskDescriptionVolumeNetworkKey) == true || values.volumeIsLocal == false
        )
    }
}
