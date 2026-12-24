import AppKit
import Foundation
import NanoIngestCore

extension AppModel {
    @discardableResult
    func addProfile() -> UUID? {
        guard canChangeFolders else { return nil }
        var profile = IngestProfile()
        profile.name = String(localized: "新导入规则")
        profile.source.volumeName = ""
        configuration.profiles.append(profile)
        return profile.id
    }

    @discardableResult
    func duplicateProfile(_ profileID: UUID) -> UUID? {
        guard canChangeFolders, var copy = configuration.profiles.first(where: { $0.id == profileID }) else {
            return nil
        }
        copy.id = UUID()
        copy.name += String(localized: " 副本")
        copy.enabled = false
        // Deletion consent belongs to the original rule and its source.
        copy.deleteSourceAfterVerifiedImport = false
        configuration.profiles.append(copy)
        return copy.id
    }

    func removeProfile(_ profileID: UUID) {
        guard canChangeFolders else { return }
        guard !ledgerRecords.contains(where: { $0.status == .staged && $0.profileID == profileID }) else {
            presentedError = String(localized: "此规则仍有待传文件。请先补传，或在账本中移除相关记录并保留暂存副本。")
            return
        }
        configuration.profiles.removeAll { $0.id == profileID }
        if configuration.profiles.isEmpty {
            configuration.profiles.append(IngestProfile())
        }
    }

    func chooseDestination(for profileID: UUID) {
        chooseFolder(title: String(localized: "选择传输目标文件夹")) { [weak self] reference in
            guard let self, self.setDestination(reference, for: profileID) else { return }
            self.suggestSMBIfNeeded()
            self.scanWhenReady(profileID)
        }
    }

    func chooseStagingFolder() {
        chooseFolder(title: String(localized: "选择本地待传文件夹")) { [weak self] reference in
            guard let self, self.setStagingFolder(reference) else { return }
            self.refreshPermissionStatus()
        }
    }

    @discardableResult
    func setDestination(_ folder: FolderReference, for id: UUID) -> Bool {
        guard canChangeFolders, let index = configuration.profiles.firstIndex(where: { $0.id == id }) else { return false }
        var update = configuration
        update.profiles[index].destination = folder
        do {
            try update.validateQueue(library.queued.filter { $0.profileID == id }, previousFolder: configuration.stagingFolder)
            configuration = update
            return true
        } catch {
            presentedError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func setStagingFolder(_ folder: FolderReference) -> Bool {
        guard canChangeFolders else { return false }
        var update = configuration
        update.stagingFolder = folder
        do {
            try update.validateQueue(library.queued, previousFolder: configuration.stagingFolder)
            configuration = update
            return true
        } catch {
            presentedError = error.localizedDescription
            return false
        }
    }

    var canChangeFolders: Bool { !isWorking && !readingLedger && maintenanceTask == nil && blockingIssue == nil }

    func pairSource(for profileID: UUID) {
        chooseFolder(title: String(localized: "选择 Nano 的 DCIM 文件夹")) { [weak self] reference in
            guard let self, self.canChangeFolders, let url = try? reference.resolvedURL() else { return }
            do {
                let values = try url.resourceValues(forKeys: [
                    .volumeURLKey, .volumeNameKey, .volumeUUIDStringKey, .volumeIsRemovableKey, .volumeIsLocalKey
                ])
                guard let mount = values.volume?.standardizedFileURL, mount.path != "/",
                      values.volumeIsLocal != false else {
                    self.presentedError = String(localized: "请选择已挂载相机或存储卡上的素材文件夹。")
                    return
                }
                let volume = self.mountedVolumes.first { $0.id == mount.path } ??
                    VolumeDescriptor(mountURL: mount, volumeName: values.volumeName ?? mount.lastPathComponent,
                                     volumeUUID: values.volumeUUIDString ?? "", isRemovable: values.volumeIsRemovable)
                guard !volume.isNetwork else {
                    self.presentedError = String(localized: "请选择已挂载相机或存储卡上的素材文件夹。")
                    return
                }
                self.updateProfile(profileID) { profile in
                    profile.pairSource(reference, on: volume)
                }
            } catch {
                self.presentedError = error.localizedDescription
                return
            }
            self.scanWhenReady(profileID)
        }
    }

    private func scanWhenReady(_ id: UUID) {
        guard monitoringStarted, let profile = configuration.profiles.first(where: { $0.id == id }),
              profile.enabled, profile.source.authorizationFolder.isConfigured, profile.destination.isConfigured
            else { return }
        checkConnectedCameras()
    }

    private func updateProfile(
        _ profileID: UUID,
        mutation: (inout IngestProfile) -> Void
    ) {
        guard let index = configuration.profiles.firstIndex(where: {
            $0.id == profileID
        }) else {
            return
        }
        mutation(&configuration.profiles[index])
    }

    private func chooseFolder(
        title: String,
        completion: (FolderReference) -> Void
    ) {
        guard canChangeFolders else { return }
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = String(localized: "选择")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard canChangeFolders else {
            presentedError = String(localized: "导入状态已改变。请等待当前操作结束后再选择文件夹。")
            return
        }
        do {
            completion(try FolderReference.make(from: url))
        } catch {
            presentedError = String(localized: "无法保存文件夹权限：\(error.localizedDescription)")
        }
    }
}

extension IngestProfile {
    mutating func pairSource(_ folder: FolderReference, on volume: VolumeDescriptor) {
        // An old rule can run immediately after a new camera is paired.
        // Never extend its deletion permission to a different source.
        if source.authorizationFolder.displayPath != folder.displayPath || source.volumeUUID.isEmpty
            || source.volumeUUID.caseInsensitiveCompare(volume.volumeUUID) != .orderedSame {
            deleteSourceAfterVerifiedImport = false
        }
        source.pair(folder, on: volume)
    }
}

// Pair with the same volume metadata used for automatic checks. In particular,
// Disk Arbitration and Finder can report different removability flags.
extension SourceMatcher {
    mutating func pair(_ folder: FolderReference, on volume: VolumeDescriptor) {
        authorizationFolder = folder
        let component = (folder.displayPath as NSString).lastPathComponent.uppercased()
        if relativeFolders == ["DJI_001"], component.hasPrefix("DJI_") { relativeFolders = ["."] }
        volumeName = volume.volumeName
        volumeUUID = volume.volumeUUID
        if let removable = volume.isRemovable { requireRemovable = removable }
    }
}
