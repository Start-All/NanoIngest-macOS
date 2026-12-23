// Compiled alongside AppModel only in the isolated documentation build.
extension AppModel {
    func loadSample(online: Bool, progressPercent: Int?, queued: Int) {
        precondition(!hasStarted && !monitoringStarted)
        hasFinishedInitialization = false  // No saves or permission checks.
        var rule = IngestProfile(name: "Osmo Nano", timeZoneIdentifier: "Etc/UTC")
        rule.source.authorizationFolder = FolderReference(displayPath: "/Volumes/CameraDemo/DCIM")
        rule.destination = FolderReference(displayPath: "/Volumes/ExampleNAS/Clips")
        configuration = AppConfiguration(profiles: [rule])
        fullDiskAccess = .granted(String(localized: "完全磁盘访问已通过实际读取检查"))
        sourceAccess = .granted(String(localized: "Nano 的 DCIM 授权位置和素材目录均可读取"))
        destinationAccess = online
            ? .granted(String(localized: "NAS 目标存在且系统报告为可写"))
            : .unavailable(String(localized: "NAS 当前未挂载，目标将在连接后重新检查"))
        stagingAccess = .granted(String(localized: "本地待传文件夹存在且系统报告为可写"))

        mountedVolumes = [VolumeDescriptor(
            mountURL: URL(fileURLWithPath: "/Volumes/CameraDemo"),
            volumeName: "Osmo Nano", isRemovable: true
        )]
        if online {
            mountedVolumes.append(VolumeDescriptor(
                mountURL: URL(fileURLWithPath: "/Volumes/ExampleNAS"),
                volumeName: "ExampleNAS", isNetwork: true
            ))
        }

        let clips: [(String, Int64)] = [
            ("DJI_0001.MP4", 428_000_000),
            ("DJI_0002.MP4", 765_000_000),
            ("DJI_0003.MP4", 512_000_000)
        ]
        let now = Date()
        ledgerRecords = clips.enumerated().map { index, entry in
            let (file, size) = entry
            let waiting = index >= clips.count - queued
            return ImportLedgerRecord(
                quickKey: file, profileID: rule.id, sourceDeviceName: "Osmo Nano",
                sourceRelativePath: "DJI_001/" + file, sourceByteCount: size,
                sourceModifiedAt: now, contentSHA256: "",
                destinationIdentity: rule.destination.displayPath,
                destinationRelativePath: "2026/2026-01-01/" + file,
                stagedRelativePath: waiting ? file : "",
                status: waiting ? .staged : .imported,
                updatedAt: now.addingTimeInterval(-Double(3 - index) * 120)
            )
        }
        isWorking = progressPercent != nil
        if let progressPercent {
            let (name, size) = clips[clips.count - queued]
            statusText = String(localized: "正在传输 \(name)")
            detailText = String(localized: "SMB 服务已出现，正在处理待传任务")
            progress = TransferProgress(
                profileName: rule.name, filename: name,
                completedBytes: size * Int64(progressPercent) / 100, totalBytes: size
            )
        } else {
            statusText = String(localized: "处理完成")
            detailText = String(localized: "已导入 \(clips.count - queued) 个，待传 \(queued) 个")
            progress = nil
        }
    }
}
