import AppKit
import DiskArbitration
import Foundation
import NanoIngestCore

final class VolumeMonitor {
    typealias MountHandler = (VolumeDescriptor) -> Void
    typealias UnmountHandler = (URL) -> Void

    private let queue = DispatchQueue(label: "com.nanoingest.volume-events")
    private let mountHandler: MountHandler
    private let unmountHandler: UnmountHandler
    private var session: DASession?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var eventDeduplicator = MountEventDeduplicator()
    private var pendingMountTokens: [String: UUID] = [:]

    init(
        mountHandler: @escaping MountHandler,
        unmountHandler: @escaping UnmountHandler
    ) {
        self.mountHandler = mountHandler
        self.unmountHandler = unmountHandler
    }

    deinit {
        stop()
    }

    func start() {
        guard session == nil, let createdSession = DASessionCreate(kCFAllocatorDefault) else {
            return
        }
        session = createdSession
        let context = Unmanaged.passUnretained(self).toOpaque()

        DARegisterDiskAppearedCallback(
            createdSession,
            nil,
            { disk, context in
                guard let context else { return }
                Unmanaged<VolumeMonitor>
                    .fromOpaque(context)
                    .takeUnretainedValue()
                    .diskChanged(disk)
            },
            context
        )

        let watchedKeys = [
            kDADiskDescriptionVolumePathKey,
            kDADiskDescriptionVolumeNameKey,
            kDADiskDescriptionVolumeUUIDKey
        ] as CFArray
        DARegisterDiskDescriptionChangedCallback(
            createdSession,
            nil,
            watchedKeys,
            { disk, _, context in
                guard let context else { return }
                Unmanaged<VolumeMonitor>
                    .fromOpaque(context)
                    .takeUnretainedValue()
                    .diskChanged(disk)
            },
            context
        )

        DARegisterDiskDisappearedCallback(
            createdSession,
            nil,
            { disk, context in
                guard let context else { return }
                Unmanaged<VolumeMonitor>
                    .fromOpaque(context)
                    .takeUnretainedValue()
                    .diskDisappeared(disk)
            },
            context
        )
        DASessionSetDispatchQueue(createdSession, queue)

        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            guard let url = notification.userInfo?[
                NSWorkspace.volumeURLUserInfoKey
            ] as? URL else {
                return
            }
            self?.queue.async {
                self?.scheduleSettledMount(for: url)
            }
        })
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            guard let url = notification.userInfo?[
                NSWorkspace.volumeURLUserInfoKey
            ] as? URL else {
                return
            }
            self?.queue.async {
                let standardized = url.standardizedFileURL
                self?.pendingMountTokens.removeValue(forKey: standardized.path)
                self?.eventDeduplicator.remove(standardized)
                self?.unmountHandler(url.standardizedFileURL)
            }
        })
    }

    func stop() {
        if let session {
            DASessionSetDispatchQueue(session, nil)
        }
        session = nil
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(center.removeObserver)
        workspaceObservers.removeAll()
        queue.async { [weak self] in
            self?.pendingMountTokens.removeAll()
            self?.eventDeduplicator.reset()
        }
    }

    func scanMountedVolumes(force: Bool = false) {
        queue.async { [weak self] in
            guard let self else { return }
            let keys: [URLResourceKey] = [
                .volumeNameKey,
                .volumeUUIDStringKey,
                .volumeIsLocalKey,
                .volumeIsRemovableKey
            ]
            let urls = FileManager.default.mountedVolumeURLs(
                includingResourceValuesForKeys: keys,
                options: [.skipHiddenVolumes]
            ) ?? []
            for url in urls {
                let descriptor = self.descriptor(for: url)
                if force {
                    self.mountHandler(descriptor)
                } else {
                    self.emit(descriptor)
                }
            }
        }
    }

    func eject(_ url: URL, completion: @escaping (String?) -> Void) {
        queue.async { [weak self] in
            guard let self,
                  let session = self.session,
                  let disk = DADiskCreateFromVolumePath(
                    kCFAllocatorDefault,
                    session,
                    url as CFURL
                  ) else {
                completion("无法创建磁盘引用")
                return
            }

            let context = Unmanaged.passRetained(EjectContext(completion)).toOpaque()
            DADiskUnmount(
                disk,
                DADiskUnmountOptions(kDADiskUnmountOptionWhole),
                { disk, dissenter, context in
                    guard let context else { return }
                    if let dissenter {
                        let callback = Unmanaged<EjectContext>
                            .fromOpaque(context)
                            .takeRetainedValue()
                        let status = DADissenterGetStatusString(dissenter) as String?
                        callback.completion(status ?? "无法卸载设备")
                        return
                    }
                    DADiskEject(
                        disk,
                        DADiskEjectOptions(kDADiskEjectOptionDefault),
                        { _, ejectDissenter, context in
                            guard let context else { return }
                            let callback = Unmanaged<EjectContext>
                                .fromOpaque(context)
                                .takeRetainedValue()
                            if let ejectDissenter {
                                let status = DADissenterGetStatusString(
                                    ejectDissenter
                                ) as String?
                                callback.completion(status ?? "无法弹出设备")
                            } else {
                                callback.completion(nil)
                            }
                        },
                        context
                    )
                },
                context
            )
        }
    }

    private func diskChanged(_ disk: DADisk) {
        guard let descriptor = descriptor(for: disk) else { return }
        scheduleSettledMount(for: descriptor.mountURL)
    }

    private func diskDisappeared(_ disk: DADisk) {
        guard let description = DADiskCopyDescription(disk) as? [String: Any],
              let path = description[
                kDADiskDescriptionVolumePathKey as String
              ] as? URL else {
            return
        }
        let standardized = path.standardizedFileURL
        pendingMountTokens.removeValue(forKey: standardized.path)
        eventDeduplicator.remove(standardized)
        unmountHandler(standardized)
    }

    private func emit(_ descriptor: VolumeDescriptor?) {
        guard let descriptor,
              eventDeduplicator.shouldEmit(descriptor) else {
            return
        }
        mountHandler(descriptor)
    }

    private func scheduleSettledMount(for mountURL: URL) {
        let standardized = mountURL.standardizedFileURL
        let path = standardized.path
        let token = UUID()
        pendingMountTokens[path] = token

        queue.asyncAfter(deadline: .now() + .milliseconds(500)) { [weak self] in
            guard let self,
                  self.pendingMountTokens[path] == token else {
                return
            }
            self.pendingMountTokens.removeValue(forKey: path)
            self.emit(self.descriptor(for: standardized))
        }
    }

    private func descriptor(for url: URL) -> VolumeDescriptor {
        if let session,
           let disk = DADiskCreateFromVolumePath(
            kCFAllocatorDefault,
            session,
            url as CFURL
           ),
           let diskDescriptor = descriptor(for: disk) {
            return diskDescriptor
        }

        let values = try? url.resourceValues(forKeys: [
            .volumeNameKey,
            .volumeUUIDStringKey,
            .volumeIsLocalKey,
            .volumeIsRemovableKey
        ])
        return VolumeDescriptor(
            mountURL: url.standardizedFileURL,
            volumeName: values?.volumeName ?? url.lastPathComponent,
            volumeUUID: values?.volumeUUIDString ?? "",
            isRemovable: values?.volumeIsRemovable,
            isNetwork: values?.volumeIsLocal == false
        )
    }

    private func descriptor(for disk: DADisk) -> VolumeDescriptor? {
        guard let description = DADiskCopyDescription(disk) as? [String: Any],
              let mountURL = description[
                kDADiskDescriptionVolumePathKey as String
              ] as? URL else {
            return nil
        }

        func string(_ key: CFString) -> String {
            if let value = description[key as String] as? String {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let value = description[key as String] as? UUID {
                return value.uuidString
            }
            if let value = description[key as String] as? NSUUID {
                return value.uuidString
            }
            if let value = description[key as String] {
                return String(describing: value)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return ""
        }

        let protocolName = string(kDADiskDescriptionDeviceProtocolKey)
        let isRemovable = (
            description[kDADiskDescriptionMediaRemovableKey as String] as? NSNumber
        )?.boolValue

        let volumeName = string(kDADiskDescriptionVolumeNameKey)
        return VolumeDescriptor(
            mountURL: mountURL.standardizedFileURL,
            volumeName: volumeName.isEmpty
                ? mountURL.lastPathComponent
                : volumeName,
            volumeUUID: string(kDADiskDescriptionVolumeUUIDKey),
            deviceVendor: string(kDADiskDescriptionDeviceVendorKey),
            deviceModel: string(kDADiskDescriptionDeviceModelKey),
            deviceProtocol: protocolName,
            isRemovable: isRemovable,
            isNetwork: !protocolName.isEmpty
                && protocolName.localizedCaseInsensitiveContains("virtual")
        )
    }
}

private final class EjectContext {
    let completion: (String?) -> Void

    init(_ completion: @escaping (String?) -> Void) {
        self.completion = completion
    }
}
