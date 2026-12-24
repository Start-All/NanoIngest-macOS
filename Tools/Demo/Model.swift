import Foundation
import NanoIngestCore

/// Paths exist only in these values. No storage, network, notification or
/// device services run in the sample build.
@MainActor
enum Samples {
    static func library(_ scene: String, percent: Int?, pending: Int) -> (AppModel, LibraryState) {
        let state = LibraryState()
        if scene == "setup" || scene == "new" { return (AppModel(preview: AppConfiguration()), state) }

        var profile = IngestProfile(timeZoneIdentifier: "Etc/UTC")
        profile.source.authorizationFolder = FolderReference(displayPath: "/Volumes/CameraDemo/DCIM")
        profile.destination = FolderReference(displayPath: "/Volumes/ExampleNAS/Clips")
        profile.folderTemplate = "{yyyy-MM-dd}"
        let configuration = AppConfiguration(profiles: [profile])
        let now = Date(timeIntervalSince1970: 1_768_661_100)
        let names = ["143529", "143122", "142106", "141510", "140146", "134655",
                     "101528", "100637", "095832", "094907", "091612", "091025", "090538", "085459"]
        let sizes: [Int64] = [1480, 870, 643, 788, 1150, 480, 712, 1050, 955, 240, 1372, 402, 619, 378]
        func name(_ index: Int) -> String {
            "DJI_202601" + (index < 6 ? "17" : "16") + "_" + names[index] + (index == 5 ? ".MOV" : ".MP4")
        }
        let files = names.indices.map { i in
            let day = i < 6 ? "17" : "16"
            let number = Int(names[i]) ?? 0
            let seconds = number / 10000 * 3600 + number / 100 % 100 * 60 + number % 100
            let time = Date(timeIntervalSince1970: Double(1_768_608_000 + seconds - (i < 6 ? 0 : 86400)))
            let updated = now.addingTimeInterval(-Double(i * 85 + (i < 6 ? 0 : 86400)))
            let same = i == 4
            return ImportLedgerRecord(quickKey: "example-\(i)", profileID: profile.id, sourceDeviceName: "Osmo Nano",
                sourceRelativePath: "DCIM/DJI_001/\(name(i))", sourceByteCount: sizes[i] * 1_000_000,
                sourceModifiedAt: time, contentSHA256: "", copyCheck: same ? .identical : .sha256,
                destinationIdentity: profile.destination.displayPath,
                destinationRelativePath: "2026-01-\(day)/\(name(i))",
                stagedRelativePath: i < pending ? "Samples/\(name(i))" : "",
                status: i < pending ? .staged : (same ? .skipped : .imported),
                mediaDate: time, mediaTimeZoneIdentifier: "Etc/UTC", updatedAt: updated)
        }
        // The newest clip moves from the camera to the ledger only after read-back.
        let cameraClip = files[0]
        let beforeCommit = ["waiting", "scanning", "direct", "verify"].contains(scene)
        let afterCommit = ["recorded", "imported", "receipt"].contains(scene)
        let cameraImport = beforeCommit || afterCommit
        if cameraImport { precondition(pending == 0) }
        let resuming = ["resume", "resumeCheck", "complete", "queueInspector", "queueTransfer"].contains(scene)
        var stats = TransferStatistics()
        stats.begin(profileID: profile.id, resuming: resuming, date: now.addingTimeInterval(-260))
        if !cameraImport {
            let delivered = files.filter { $0.status == .imported }
            for file in delivered.prefix(resuming ? 2 - pending : 8).reversed() { stats.stored(file) }
        }
        var sample: TransferProgress?
        if let percent {
            let index = max(0, pending - 1)
            let bytes = cameraImport ? cameraClip.sourceByteCount : (resuming ? sizes[index] * 1_000_000 : 2_480_000_000)
            let position = bytes * Int64(percent) / 100
            let reading = ["verify", "recorded", "resumeCheck"].contains(scene)
            // Advance the rolling trace with the byte counter for each phase.
            let speed = reading ? 92.0 : (pending == 2 ? 39.0 : 46.0)
            let tick = Double(position) / (speed * 500_000)
            var cursor = position
            var samples = [TransferProgress]()
            for indexInTime in (0...60).reversed() {
                var item = TransferProgress(profileName: profile.name,
                    filename: cameraImport ? cameraClip.name : (resuming ? name(index) : "DJI_20260117_143802.MP4"),
                    completedBytes: reading ? bytes : cursor, totalBytes: bytes, profileID: profile.id,
                    writingToQueue: scene == "staging", readBackBytes: reading ? cursor : nil)
                item.destinationSubfolder = "2026-01-17"
                samples.append(item)
                let phase = Double(indexInTime)
                let slope = min(1, phase / 10) * 11 + phase * 0.19
                let rate = 15.0 + slope + 6 * sin((phase - 6) / 4.2) + 2 * cos(phase / 1.8) + 2 * sin(phase * 2.33)
                if resuming || cameraImport {
                    let t = tick + phase - 60
                    let motion = 1 + 0.13 * sin(t / 3.5) + 0.06 * cos(t / 1.8) + 0.04 * sin(t * 2.35)
                    cursor -= Int64(speed * motion * 500_000)
                } else {
                    cursor -= indexInTime == 60 ? 21_300_000 : Int64(rate * 500_000)
                }
                if cursor < 0 { break }
            }
            for (index, item) in samples.reversed().enumerated() { stats.observe(item, uptime: Double(index) * 0.5) }
            sample = samples.first
        }
        if afterCommit { stats.stored(cameraClip) }
        if sample == nil { stats.finish([], date: now) }
        let model = AppModel(preview: configuration, statistics: stats)
        model.ledgerRecords = beforeCommit ? Array(files.dropFirst()) : files
        let camera = VolumeDescriptor(mountURL: URL(fileURLWithPath: "/Volumes/CameraDemo", isDirectory: true),
            volumeName: "Osmo Nano", deviceVendor: "DJI", deviceModel: "Osmo Nano", deviceProtocol: "USB", isRemovable: true)
        let offline = scene == "offline" || scene == "staging"
        let attached = !resuming && !["offline", "idle", "waiting", "queue"].contains(scene)
        let target = VolumeDescriptor(mountURL: URL(fileURLWithPath: "/Volumes/ExampleNAS", isDirectory: true),
                                      volumeName: "ExampleNAS", isNetwork: true)
        model.mountedVolumes = (attached ? [camera] : []) + (offline ? [] : [target])
        let sourceAccess: PermissionCheck = attached ? .granted(String(localized: "Nano 的 DCIM 授权位置和素材目录均可读取"))
            : .unavailable(String(localized: "Nano 当前未连接，或已授权路径已经移动"))
        let destinationAccess: PermissionCheck = offline ? .unavailable(String(localized: "NAS 当前未挂载，目标将在连接后重新检查"))
            : .granted(String(localized: "NAS 目标存在且系统报告为可写"))
        model.stagingAccess = .granted(String(localized: "本地待传文件夹存在且系统报告为可写"))
        model.ruleAccess[profile.id] = RuleAccess(source: sourceAccess, destination: destinationAccess)
        model.notificationAccess = .notConfigured(String(localized: "未启用 macOS 通知"))
        if scene == "idle" || scene == "waiting" {
            model.activity = .idle
            model.resetStatistics()
        } else if scene == "scanning" {
            model.resetStatistics()
            model.isWorking = true
            model.activity = .scanning
            model.statusText = String(localized: "正在检查 \(camera.volumeName)")
            model.detailText = String(localized: "确认是否存在需要传输的新素材")
        } else if let sample {
            model.isWorking = true
            model.activity = resuming ? .resuming : .importing
            model.progress = scene == "recorded" ? nil : sample
        } else if pending > 0 {
            model.statusText = scene == "offline" ? String(localized: "目标离线") : String(localized: "等待补传")
            model.activity = .staged
        } else {
            model.presentImportResult()
        }
        switch scene {
        case "receipt":
            state.navigate(.history)
            state.selected = [.file(cameraClip.id)]
        case "inspector":
            state.navigate(.history)
            state.selected = [.file(model.ledgerRecords[2].id)]
            state.inspector = true
        case "folders": state.navigate(.history); state.query.order = .folders
        case "eject": model.waitingForEject = camera
        case "issue":
            model.statusText = String(localized: "处理完成，但有错误")
            model.activity = .issue
            model.detailText = String(localized: "SHA-256 不一致")
        case "rules": state.navigate(.rules)
        case "history": state.navigate(.history)
        case "queue", "queueTransfer": state.navigate(.queue)
        case "queueInspector":
            state.navigate(.queue)
            state.selected = [.file(model.ledgerRecords[0].id)]
            state.inspector = true
        case "settings": state.preferences(.general)
        case "storage": state.preferences(.storage)
        case "notifications": state.preferences(.notifications)
        case "data": state.preferences(.data)
        default: break
        }
        return (model, state)
    }
}
