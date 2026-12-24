import AppKit
import DiskArbitration
import Foundation
import NanoIngestCore

/// Disk Arbitration and workspace callbacks share the main queue. Filesystem
/// metadata is read by VolumeProbe. Late results from old mounts are discarded.
@MainActor
final class VolumeMonitor {
    private let mountHandler: (VolumeDescriptor, Bool) -> Void
    private let unmountHandler: (URL) -> Void
    private let wakeHandler: () -> Void
    private let manualScanFinished: ([VolumeDescriptor]?) -> Void
    private let probe = VolumeProbe()
    private var session: DASession?
    private var observers: [NSObjectProtocol] = []
    private var gate = MountEventDeduplicator()
    private var known: [String: VolumeDescriptor] = [:]
    private var pending: [String: Task<Void, Never>] = [:]
    private var inventory: Task<Void, Never>?
    private var revision = 0
    private var manualScanPending = false

    init(mountHandler: @escaping (VolumeDescriptor, Bool) -> Void, unmountHandler: @escaping (URL) -> Void,
         wakeHandler: @escaping () -> Void = {},
         manualScanFinished: @escaping ([VolumeDescriptor]?) -> Void = { _ in }) {
        self.mountHandler = mountHandler
        self.unmountHandler = unmountHandler
        self.wakeHandler = wakeHandler
        self.manualScanFinished = manualScanFinished
    }

    func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                     NSWorkspace.didWakeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
                MainActor.assumeIsolated {
                    guard let self, !self.observers.isEmpty else { return }
                    if name == NSWorkspace.didWakeNotification {
                        self.wakeHandler()
                        self.scanMountedVolumes(force: true)
                    } else if let url {
                        self.changed(url, removed: name == NSWorkspace.didUnmountNotification)
                    }
                }
            })
        }

        guard let session = DASessionCreate(kCFAllocatorDefault) else { return }
        self.session = session
        let context = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, { disk, pointer in
            VolumeMonitor.receive(disk, pointer, removed: false)
        }, context)
        let keys = [kDADiskDescriptionVolumePathKey, kDADiskDescriptionVolumeNameKey,
                    kDADiskDescriptionVolumeUUIDKey] as CFArray
        DARegisterDiskDescriptionChangedCallback(session, nil, keys, { disk, _, pointer in
            VolumeMonitor.receive(disk, pointer, removed: false)
        }, context)
        DARegisterDiskDisappearedCallback(session, nil, { disk, pointer in
            VolumeMonitor.receive(disk, pointer, removed: true)
        }, context)
        DASessionSetDispatchQueue(session, .main)
    }

    func stop() {
        if let session { DASessionSetDispatchQueue(session, nil) }
        session = nil
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach(center.removeObserver)
        observers.removeAll()
        inventory?.cancel()
        pending.values.forEach { $0.cancel() }
        pending.removeAll()
        known.removeAll()
        manualScanPending = false
        gate.reset()
    }

    func scanMountedVolumes(force: Bool = false, manual: Bool = false) {
        // Wake and mount bursts can invalidate an inventory. Carry an explicit
        // check through every replacement, including while automation is paused.
        manualScanPending = manualScanPending || manual
        inventory?.cancel()
        inventory = Task { [weak self, probe, revision] in
            let result = await probe.all()
            guard !Task.isCancelled, let self else { return }
            if self.revision != revision {
                self.scanMountedVolumes(force: force)
                return
            }
            let requested = self.manualScanPending
            self.manualScanPending = false
            defer { if requested { self.manualScanFinished(result) } }
            guard let values = result else { return }
            let visible = Set(values.map(\.id))
            for (key, volume) in self.known where !visible.contains(key) { self.changed(volume.mountURL, removed: true) }
            for volume in values { self.emit(volume, force: force || requested, manual: requested) }
        }
    }

    private nonisolated static func receive(_ disk: DADisk, _ pointer: UnsafeMutableRawPointer?, removed: Bool) {
        guard let pointer, let info = DADiskCopyDescription(disk) as? [String: Any],
              let url = info[kDADiskDescriptionVolumePathKey as String] as? URL else { return }
        // Disk Arbitration delivers this callback on the configured main queue.
        // Keep the borrowed C context inside this synchronous callback.
        let monitor = Unmanaged<VolumeMonitor>.fromOpaque(pointer).takeUnretainedValue()
        MainActor.assumeIsolated {
            guard monitor.session != nil else { return }
            monitor.changed(url, removed: removed)
        }
    }

    private func changed(_ mount: URL, removed: Bool) {
        let url = mount.standardizedFileURL
        let key = url.path
        guard !observers.isEmpty, key != "/" else { return }
        revision &+= 1
        pending.removeValue(forKey: key)?.cancel()
        if removed {
            gate.remove(url)
            if known.removeValue(forKey: key) != nil { unmountHandler(url) }
            return
        }
        pending[key] = Task { [weak self, probe] in
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            let volume = await probe.describe(url)
            guard let self, !Task.isCancelled else { return }
            self.pending.removeValue(forKey: key)
            if let volume { self.emit(volume, force: false) }
        }
    }

    private func emit(_ volume: VolumeDescriptor, force: Bool, manual: Bool = false) {
        if gate.shouldEmit(volume) || force {
            known[volume.id] = volume
            mountHandler(volume, manual)
        }
    }

    func eject(_ volume: VolumeDescriptor, completion: @escaping (String?) -> Void) {
        guard !volume.isNetwork, volume.id != "/", known[volume.id] == volume, let session,
              let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, volume.mountURL as CFURL),
              let info = DADiskCopyDescription(disk) as? [String: Any],
              (info[kDADiskDescriptionVolumePathKey as String] as? URL)?.standardizedFileURL.path == volume.id,
              (info[kDADiskDescriptionVolumeNetworkKey as String] as? Bool) != true,
              (info[kDADiskDescriptionDeviceInternalKey as String] as? Bool) != true || volume.isRemovable == true,
              let whole = DADiskCopyWholeDisk(disk) else {
            completion(String(localized: "无法创建磁盘引用"))
            return
        }
        let uuid = VolumeDescriptionParser.string(from: info[kDADiskDescriptionVolumeUUIDKey as String])
        let name = VolumeDescriptionParser.string(from: info[kDADiskDescriptionVolumeNameKey as String])
        guard name == volume.volumeName,
              volume.volumeUUID.isEmpty || volume.volumeUUID.caseInsensitiveCompare(uuid) == .orderedSame else {
            completion(String(localized: "设备已更换，未执行弹出"))
            return
        }
        DiskEjection.perform(whole, completion: completion)
    }
}

/// Ownership moves from the unmount callback to the eject callback on success.
/// Report success only when both operations complete without a dissenter.
private final class DiskEjection {
    let completion: (String?) -> Void

    init(_ completion: @escaping (String?) -> Void) { self.completion = completion }

    static func perform(_ disk: DADisk, completion: @escaping (String?) -> Void) {
        let context = Unmanaged.passRetained(DiskEjection(completion)).toOpaque()
        DADiskUnmount(disk, DADiskUnmountOptions(kDADiskUnmountOptionWhole), { disk, error, pointer in
            guard let pointer else { return }
            if let error {
                let request = Unmanaged<DiskEjection>.fromOpaque(pointer).takeRetainedValue()
                request.completion(DADissenterGetStatusString(error) as String? ?? String(localized: "无法卸载设备"))
                return
            }
            DADiskEject(disk, DADiskEjectOptions(kDADiskEjectOptionDefault), { _, error, pointer in
                guard let pointer else { return }
                let request = Unmanaged<DiskEjection>.fromOpaque(pointer).takeRetainedValue()
                if let error {
                    request.completion(DADissenterGetStatusString(error) as String? ?? String(localized: "无法弹出设备"))
                } else {
                    request.completion(nil)
                }
            }, pointer)
        }, context)
    }
}
