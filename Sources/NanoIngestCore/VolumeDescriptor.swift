import Foundation

public struct VolumeDescriptor: Codable, Hashable, Identifiable, Sendable {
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
    private var emitted: [String: VolumeDescriptor] = [:]

    public init() {}

    public mutating func shouldEmit(_ descriptor: VolumeDescriptor) -> Bool {
        let path = descriptor.mountURL.standardizedFileURL.path
        let name = descriptor.volumeName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !path.isEmpty, !name.isEmpty else { return false }
        guard emitted[path] != descriptor else { return false }
        emitted[path] = descriptor
        return true
    }

    public mutating func remove(_ mountURL: URL) {
        emitted.removeValue(forKey: mountURL.standardizedFileURL.path)
    }

    public mutating func reset() {
        emitted.removeAll()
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
