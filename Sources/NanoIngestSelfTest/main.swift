import CoreFoundation
import Foundation
import Darwin
import NanoIngestCore

@main
struct NanoIngestSelfTest {
    static func main() async {
        var runner = TestRunner()
        runner.run("模板时区与文件名") {
            let date = Date(timeIntervalSince1970: 1_769_292_000)
            let folder = try TemplateRenderer.renderFolder(
                template: "{yyyy}/{yyyy-MM-dd}",
                date: date,
                timeZoneIdentifier: "Etc/UTC"
            )
            let filename = try TemplateRenderer.renderFilename(
                template: "{yyyyMMdd}_{stem}",
                date: date,
                sourceURL: URL(fileURLWithPath: "DJI_0001.MP4"),
                timeZoneIdentifier: "Etc/UTC"
            )
            try check(folder.contains("/"), "目录模板未生成层级")
            try check(filename.hasSuffix("_DJI_0001.MP4"), "文件扩展名未保留")
        }

        runner.run("模板路径穿越防护") {
            do {
                _ = try TemplateRenderer.renderFolder(
                    template: "../{yyyy}",
                    date: Date(),
                    timeZoneIdentifier: "UTC"
                )
                throw TestFailure("不安全模板未被拒绝")
            } catch is NanoIngestError {
                return
            }
        }

        runner.run("MP4 内嵌时间读取") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let movieURL = root.appendingPathComponent("sample.mp4")
            let expected = Date(timeIntervalSince1970: 1_700_000_000)
            var mvhdPayload = Data([0, 0, 0, 0])
            appendUInt32(
                UInt32(expected.timeIntervalSince1970) + 2_082_844_800,
                to: &mvhdPayload
            )
            appendUInt32(0, to: &mvhdPayload)
            let mvhd = atom(type: "mvhd", payload: mvhdPayload)
            try atom(type: "moov", payload: mvhd).write(to: movieURL)
            let parsed = MediaDateReader.mp4CreationDate(for: movieURL)
            try check(parsed != nil, "没有读出 mvhd 时间")
            try check(
                abs((parsed?.timeIntervalSince1970 ?? 0)
                    - expected.timeIntervalSince1970) < 1,
                "MP4 时间计算错误"
            )
        }

        runner.run("v1 配置无损迁移") {
            let encoder = JSONEncoder()
            let original = AppConfiguration()
            let encoded = try encoder.encode(original)
            var object = try JSONSerialization.jsonObject(
                with: encoded
            ) as! [String: Any]
            object.removeValue(forKey: "interfaceMode")
            object.removeValue(forKey: "telegram")
            var profiles = object["profiles"] as! [[String: Any]]
            profiles[0].removeValue(forKey: "autoEjectWhenNoMedia")
            object["profiles"] = profiles
            object["schemaVersion"] = 1
            let legacyData = try JSONSerialization.data(withJSONObject: object)
            let migrated = try JSONDecoder().decode(
                AppConfiguration.self,
                from: legacyData
            )
            try check(
                migrated.interfaceMode == .advanced,
                "旧配置没有保留高级界面"
            )
            try check(
                migrated.telegram.enabled == false,
                "旧配置迁移后意外启用了 Telegram"
            )
            try check(
                migrated.profiles.first?.name == original.profiles.first?.name,
                "旧导入规则没有保留"
            )
            try check(
                migrated.profiles.first?.autoEjectWhenNoMedia == false,
                "旧导入规则意外启用了无媒体自动弹出"
            )
        }

        runner.run("v2 Telegram 配置迁移") {
            let encoder = JSONEncoder()
            let original = AppConfiguration(
                telegram: TelegramSettings(
                    enabled: true,
                    chatID: "123456",
                    notifyOnSuccess: false,
                    notifyOnStaged: true,
                    notifyOnFailure: false
                )
            )
            let encoded = try encoder.encode(original)
            var object = try JSONSerialization.jsonObject(
                with: encoded
            ) as! [String: Any]
            var telegram = object["telegram"] as! [String: Any]
            telegram.removeValue(forKey: "botToken")
            telegram.removeValue(forKey: "notifyOnStart")
            telegram.removeValue(forKey: "notifyOnSafeEject")
            object["telegram"] = telegram
            var profiles = object["profiles"] as! [[String: Any]]
            profiles[0].removeValue(forKey: "autoEjectWhenNoMedia")
            object["profiles"] = profiles
            object["schemaVersion"] = 2

            let legacyData = try JSONSerialization.data(withJSONObject: object)
            let migrated = try JSONDecoder().decode(
                AppConfiguration.self,
                from: legacyData
            )
            try check(migrated.schemaVersion == 4, "配置版本没有升级")
            try check(migrated.telegram.botToken.isEmpty, "旧配置产生了意外 Token")
            try check(
                migrated.telegram.notifyOnStart,
                "旧配置迁移后没有默认启用开始通知"
            )
            try check(
                migrated.telegram.notifyOnSafeEject,
                "旧配置迁移后没有默认启用安全弹出通知"
            )
            try check(
                migrated.telegram.chatID == "123456"
                    && !migrated.telegram.notifyOnSuccess
                    && migrated.telegram.notifyOnStaged
                    && !migrated.telegram.notifyOnFailure,
                "旧 Telegram 通知偏好没有保留"
            )
        }

        runner.run("新安装默认关闭通知与 SMB 自动连接，网络地址为空") {
            let defaults = AppConfiguration()
            try check(
                !defaults.autoConnectSMB && defaults.smbURL.isEmpty
                    && defaults.bonjourServiceName.isEmpty,
                "新安装不应预置服务器地址或 Bonjour 服务名称"
            )
            try check(
                !AppConfiguration().notificationsEnabled,
                "新安装不应在用户操作前启用系统通知"
            )
        }

        runner.run("Disk Arbitration 的 CFUUID 可正确解析") {
            let expected = "00000000-0000-4000-8000-000000000001"
            guard let value = CFUUIDCreateFromString(
                kCFAllocatorDefault,
                expected as CFString
            ) else {
                throw TestFailure("无法创建 CFUUID 测试值")
            }
            try check(
                VolumeDescriptionParser.string(from: value) == expected,
                "CFUUID 没有转换成可匹配的 UUID 字符串"
            )
        }

        runner.run("挂载事件等待完整描述并可在重启后重新触发") {
            let mountURL = URL(
                fileURLWithPath: "/Volumes/Osmo Nano",
                isDirectory: true
            )
            var gate = MountEventDeduplicator()
            let incomplete = VolumeDescriptor(mountURL: mountURL)
            let complete = VolumeDescriptor(
                mountURL: mountURL,
                volumeName: "Osmo Nano",
                volumeUUID: "TEST-UUID",
                isRemovable: true
            )
            try check(
                !gate.shouldEmit(incomplete),
                "字段不完整的卷描述被过早标记为已处理"
            )
            try check(
                gate.shouldEmit(complete),
                "完整挂载描述没有触发事件"
            )
            try check(
                !gate.shouldEmit(complete),
                "同一次挂载事件没有去重"
            )
            gate.reset()
            try check(
                gate.shouldEmit(complete),
                "监听器重启后旧去重状态仍然残留"
            )
        }

        runner.run("Bonjour 重复启动不会重新进入启动中") {
            var gate = OneShotStartGate()
            try check(gate.beginIfNeeded(), "首次启动没有被允许")
            try check(
                !gate.beginIfNeeded(),
                "已运行的 Bonjour 被当成新任务重复启动"
            )
            gate.reset()
            try check(gate.beginIfNeeded(), "停止后无法重新启动 Bonjour")
        }

        await runner.runAsync("授权 DCIM 后事务直传与重复连接去重") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let authorizationRoot = sourceRoot.appendingPathComponent(
                "DCIM",
                isDirectory: true
            )
            let sourceFolder = authorizationRoot.appendingPathComponent(
                "DJI_001",
                isDirectory: true
            )
            let destination = root.appendingPathComponent(
                "Destination",
                isDirectory: true
            )
            let staging = root.appendingPathComponent("Staging", isDirectory: true)
            try FileManager.default.createDirectory(
                at: sourceFolder,
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: destination,
                withIntermediateDirectories: true
            )
            let sourceFile = sourceFolder.appendingPathComponent("DJI_0001.MP4")
            try Data(repeating: 0x5A, count: 256 * 1_024).write(to: sourceFile)
            let secondSourceFile = sourceFolder.appendingPathComponent("DJI_0002.MP4")
            try Data(repeating: 0x6B, count: 128 * 1_024).write(
                to: secondSourceFile
            )

            let database = ImportDatabase(
                baseURL: root.appendingPathComponent("Database")
            )
            let engine = TransferEngine(database: database)
            var profile = IngestProfile()
            profile.source.volumeName = "Osmo Nano"
            profile.source.volumeUUID = "TEST-UUID"
            profile.source.authorizationFolder = FolderReference(
                displayPath: authorizationRoot.path
            )
            profile.source.relativeFolders = ["DJI_001"]
            profile.destination = FolderReference(displayPath: destination.path)
            profile.folderTemplate = "{yyyy-MM-dd}"
            profile.verification = .sha256
            let configuration = AppConfiguration(
                profiles: [profile],
                stagingFolder: FolderReference(displayPath: staging.path)
            )
            let descriptor = VolumeDescriptor(
                mountURL: sourceRoot,
                volumeName: "Osmo Nano",
                volumeUUID: "TEST-UUID",
                isRemovable: true
            )

            let firstStarts = LockedArray<TransferStartContext>()
            let first = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in },
                onTransferStarted: { firstStarts.append($0) }
            )
            try check(first.count == 2, "首次导入事件数量错误")
            try check(
                first.allSatisfy { $0.status == .imported },
                "首次导入未全部成功"
            )
            try check(
                firstStarts.count == 1,
                "多个待传文件没有合并成一次开始事件"
            )
            try check(
                firstStarts.values.first?.profileName == profile.name,
                "开始事件没有携带实际执行的规则"
            )
            try check(
                FileManager.default.fileExists(
                    atPath: first.first?.destinationPath ?? ""
                ),
                "目标文件不存在"
            )
            try check(
                !FileManager.default.contentsOfDirectorySafely(at: destination)
                    .contains { $0.lastPathComponent.contains(".partial") },
                "残留临时文件"
            )

            let duplicateStarts = LockedArray<TransferStartContext>()
            let second = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in },
                onTransferStarted: { duplicateStarts.append($0) }
            )
            try check(second.isEmpty, "重复连接时没有正确去重")
            try check(
                duplicateStarts.count == 0,
                "没有待传文件时仍产生了开始事件"
            )

            let ledger = await database.ledgerSnapshot()
            guard let retryRecord = ledger.first(where: {
                $0.sourceRelativePath.hasSuffix("DJI_0001.MP4")
            }) else {
                throw TestFailure("账本中没有找到待重传记录")
            }
            let retryTarget = destination.appendingPathComponent(
                retryRecord.destinationRelativePath
            )
            try Data(
                repeating: 0x00,
                count: Int(retryRecord.sourceByteCount)
            ).write(to: retryTarget)
            let requestedCount = try await database.requestRetry(
                recordIDs: [retryRecord.id]
            )
            try check(requestedCount == 1, "没有标记选中的重传记录")
            let markedLedger = await database.ledgerSnapshot()
            try check(
                markedLedger.first {
                    $0.id == retryRecord.id
                }?.retryRequestedAt != nil,
                "重传标记没有写入账本"
            )

            let retryStarts = LockedArray<TransferStartContext>()
            let retryEvents = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in },
                onTransferStarted: { retryStarts.append($0) }
            )
            try check(retryEvents.count == 1, "重传处理了未选中的文件")
            try check(
                retryEvents.first?.status == .imported,
                "重传没有完成导入"
            )
            try check(retryStarts.count == 1, "重传没有触发一次开始事件")
            try check(
                retryEvents.first?.destinationPath == retryTarget.path,
                "重传没有覆盖账本保存的实际目标"
            )
            let retriedData = try Data(contentsOf: retryTarget)
            let sourceData = try Data(contentsOf: sourceFile)
            try check(
                retriedData == sourceData,
                "重传后的目标内容与来源不一致"
            )
            let retriedLedger = await database.ledgerSnapshot()
            try check(retriedLedger.count == 2, "重传产生了额外账本记录")
            try check(
                retriedLedger.first {
                    $0.id == retryRecord.id
                }?.retryRequestedAt == nil,
                "重传成功后没有清除请求标记"
            )

            let removedCount = try await database.removeRecords(
                recordIDs: [retryRecord.id]
            )
            try check(removedCount == 1, "没有移除选中的账本记录")
            try check(
                FileManager.default.fileExists(atPath: retryTarget.path),
                "移除账本时错误删除了目标素材"
            )
        }

        await runner.runAsync("重置账本不会删除任何素材") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let databaseRoot = root.appendingPathComponent(
                "Database",
                isDirectory: true
            )
            let preservedFile = root.appendingPathComponent("preserved.mp4")
            try Data(repeating: 0x7C, count: 1_024).write(to: preservedFile)
            let database = ImportDatabase(baseURL: databaseRoot)
            let profileID = UUID()
            try await database.upsert(ImportLedgerRecord(
                quickKey: "reset-test",
                profileID: profileID,
                sourceRelativePath: "DJI_001/preserved.mp4",
                sourceByteCount: 1_024,
                sourceModifiedAt: Date(),
                contentSHA256: "",
                destinationIdentity: root.path,
                destinationRelativePath: "2026/2026-07-25/preserved.mp4",
                stagedRelativePath: preservedFile.lastPathComponent,
                status: .staged
            ))

            try await database.reset()
            let resetLedger = await database.ledgerSnapshot()
            try check(
                resetLedger.isEmpty,
                "重置后账本仍有记录"
            )
            try check(
                FileManager.default.fileExists(atPath: preservedFile.path),
                "重置账本错误删除了素材文件"
            )
        }

        await runner.runAsync("没有候选素材时不启动传输") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let authorizationRoot = sourceRoot.appendingPathComponent(
                "DCIM",
                isDirectory: true
            )
            let sourceFolder = authorizationRoot.appendingPathComponent(
                "DJI_001",
                isDirectory: true
            )
            let destination = root.appendingPathComponent(
                "Destination",
                isDirectory: true
            )
            try FileManager.default.createDirectory(
                at: sourceFolder,
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: destination,
                withIntermediateDirectories: true
            )
            try Data("not media".utf8).write(
                to: sourceFolder.appendingPathComponent("README.txt")
            )

            let database = ImportDatabase(
                baseURL: root.appendingPathComponent("Database")
            )
            let engine = TransferEngine(database: database)
            var profile = IngestProfile()
            profile.source.volumeName = "Osmo Nano"
            profile.source.authorizationFolder = FolderReference(
                displayPath: authorizationRoot.path
            )
            profile.source.relativeFolders = ["DJI_001"]
            profile.destination = FolderReference(displayPath: destination.path)
            let configuration = AppConfiguration(profiles: [profile])
            let descriptor = VolumeDescriptor(
                mountURL: sourceRoot,
                volumeName: "Osmo Nano",
                isRemovable: true
            )
            let starts = LockedArray<TransferStartContext>()
            let matchingProfileIDs = await engine.matchingProfileIDs(
                for: descriptor,
                configuration: configuration
            )
            try check(
                matchingProfileIDs == [profile.id],
                "有效规则没有进入精确匹配结果"
            )

            let events = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in },
                onTransferStarted: { starts.append($0) }
            )
            try check(events.isEmpty, "没有候选素材时产生了传输事件")
            try check(starts.count == 0, "没有候选素材时触发了开始事件")

            var usbOnlyProfile = profile
            usbOnlyProfile.id = UUID()
            usbOnlyProfile.source.requireUSB = true
            let mismatchedIDs = await engine.matchingProfileIDs(
                for: descriptor,
                configuration: AppConfiguration(profiles: [usbOnlyProfile])
            )
            try check(
                mismatchedIDs.isEmpty,
                "未满足完整设备条件的规则进入了精确匹配结果"
            )
        }

        await runner.runAsync("来源目录异常会明确失败") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let authorizationRoot = sourceRoot.appendingPathComponent(
                "DCIM",
                isDirectory: true
            )
            let destination = root.appendingPathComponent(
                "Destination",
                isDirectory: true
            )
            let staging = root.appendingPathComponent("Staging", isDirectory: true)
            try FileManager.default.createDirectory(
                at: authorizationRoot,
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: destination,
                withIntermediateDirectories: true
            )

            let database = ImportDatabase(
                baseURL: root.appendingPathComponent("Database")
            )
            let engine = TransferEngine(database: database)
            var profile = IngestProfile()
            profile.source.volumeName = "Osmo Nano"
            profile.source.authorizationFolder = FolderReference(
                displayPath: authorizationRoot.path
            )
            profile.source.relativeFolders = ["不存在"]
            profile.destination = FolderReference(displayPath: destination.path)
            let configuration = AppConfiguration(
                profiles: [profile],
                stagingFolder: FolderReference(displayPath: staging.path)
            )
            let descriptor = VolumeDescriptor(
                mountURL: sourceRoot,
                volumeName: "Osmo Nano",
                isRemovable: true
            )

            let starts = LockedArray<TransferStartContext>()
            let events = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in },
                onTransferStarted: { starts.append($0) }
            )
            try check(events.count == 1, "来源异常没有生成单独事件")
            try check(events.first?.status == .failed, "来源异常未标记失败")
            try check(
                events.first?.message.contains("没有找到配置的素材目录") == true,
                "来源异常信息不明确"
            )
            try check(starts.count == 0, "来源无有效文件时产生了开始事件")
        }

        await runner.runAsync("NAS 离线暂存与恢复补传") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let authorizationRoot = sourceRoot.appendingPathComponent(
                "DCIM",
                isDirectory: true
            )
            let sourceFolder = authorizationRoot.appendingPathComponent(
                "DJI_001",
                isDirectory: true
            )
            let destination = root.appendingPathComponent("OfflineDestination")
            let staging = root.appendingPathComponent("Staging", isDirectory: true)
            try FileManager.default.createDirectory(
                at: sourceFolder,
                withIntermediateDirectories: true
            )
            let sourceFile = sourceFolder.appendingPathComponent("DJI_0002.MP4")
            try Data(repeating: 0xC3, count: 128 * 1_024).write(to: sourceFile)

            let database = ImportDatabase(
                baseURL: root.appendingPathComponent("Database")
            )
            let engine = TransferEngine(database: database)
            var profile = IngestProfile()
            profile.source.volumeName = "Osmo Nano"
            profile.source.authorizationFolder = FolderReference(
                displayPath: authorizationRoot.path
            )
            profile.source.relativeFolders = ["DJI_001"]
            profile.destination = FolderReference(displayPath: destination.path)
            profile.folderTemplate = "{yyyy-MM-dd}"
            let configuration = AppConfiguration(
                profiles: [profile],
                stagingFolder: FolderReference(displayPath: staging.path),
                stagingLimitGB: 1
            )
            let descriptor = VolumeDescriptor(
                mountURL: sourceRoot,
                volumeName: "Osmo Nano",
                isRemovable: true
            )

            let staged = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in }
            )
            try check(staged.first?.status == .staged, "离线时没有进入待传区")
            try check(
                FileManager.default.fileExists(
                    atPath: staged.first?.destinationPath ?? ""
                ),
                "暂存文件不存在"
            )

            try FileManager.default.createDirectory(
                at: destination,
                withIntermediateDirectories: true
            )
            let flushed = await engine.flushStaging(
                configuration: configuration,
                progress: { _ in }
            )
            try check(flushed.first?.status == .imported, "恢复后补传失败")
            try check(
                FileManager.default.fileExists(
                    atPath: flushed.first?.destinationPath ?? ""
                ),
                "补传目标文件不存在"
            )
            try check(
                !FileManager.default.fileExists(
                    atPath: staged.first?.destinationPath ?? ""
                ),
                "补传后暂存副本未清理"
            )

            guard let importedRecord = await database.ledgerSnapshot().first,
                  let importedPath = flushed.first?.destinationPath else {
                throw TestFailure("补传完成后没有找到导入账本")
            }
            let importedURL = URL(fileURLWithPath: importedPath)
            try Data(
                repeating: 0x00,
                count: Int(importedRecord.sourceByteCount)
            ).write(to: importedURL)
            _ = try await database.requestRetry(
                recordIDs: [importedRecord.id]
            )

            let heldDestination = root.appendingPathComponent(
                "HeldDestination",
                isDirectory: true
            )
            try FileManager.default.moveItem(
                at: destination,
                to: heldDestination
            )
            let restaged = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in }
            )
            try check(
                restaged.first?.status == .staged,
                "重传时 NAS 离线没有重新进入待传区"
            )
            let restagedLedger = await database.ledgerSnapshot()
            try check(
                restagedLedger.first?.retryRequestedAt != nil,
                "重传进入待传区后过早清除了重传标记"
            )

            try FileManager.default.moveItem(
                at: heldDestination,
                to: destination
            )
            let retryFlushed = await engine.flushStaging(
                configuration: configuration,
                progress: { _ in }
            )
            try check(
                retryFlushed.first?.status == .imported,
                "重传暂存文件没有覆盖最终目标"
            )
            let finalData = try Data(contentsOf: importedURL)
            let originalData = try Data(contentsOf: sourceFile)
            try check(
                finalData == originalData,
                "重传补传后的目标内容不正确"
            )
            let finalLedger = await database.ledgerSnapshot()
            try check(
                finalLedger.first?.retryRequestedAt == nil,
                "最终目标覆盖成功后没有清除重传标记"
            )
        }

        runner.finish()
    }
}

private struct TestRunner {
    private(set) var passed = 0
    private(set) var failed = 0

    mutating func run(_ name: String, test: () throws -> Void) {
        do {
            try test()
            passed += 1
            print("✓ \(name)")
        } catch {
            failed += 1
            print("✗ \(name): \(error.localizedDescription)")
        }
    }

    mutating func runAsync(
        _ name: String,
        test: () async throws -> Void
    ) async {
        do {
            try await test()
            passed += 1
            print("✓ \(name)")
        } catch {
            failed += 1
            print("✗ \(name): \(error.localizedDescription)")
        }
    }

    func finish() -> Never {
        print("\n\(passed) passed, \(failed) failed")
        exit(failed == 0 ? EXIT_SUCCESS : EXIT_FAILURE)
    }
}

private struct TestFailure: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

private final class LockedArray<Element>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Element] = []

    var values: [Element] {
        lock.withLock { storage }
    }

    var count: Int {
        lock.withLock { storage.count }
    }

    func append(_ value: Element) {
        lock.withLock {
            storage.append(value)
        }
    }
}

private func check(
    _ condition: @autoclosure () -> Bool,
    _ message: String
) throws {
    if !condition() {
        throw TestFailure(message)
    }
}

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("NanoIngestTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
        at: url,
        withIntermediateDirectories: true
    )
    return url
}

private func atom(type: String, payload: Data) -> Data {
    var data = Data()
    appendUInt32(UInt32(payload.count + 8), to: &data)
    data.append(type.data(using: .ascii)!)
    data.append(payload)
    return data
}

private func appendUInt32(_ value: UInt32, to data: inout Data) {
    data.append(UInt8((value >> 24) & 0xFF))
    data.append(UInt8((value >> 16) & 0xFF))
    data.append(UInt8((value >> 8) & 0xFF))
    data.append(UInt8(value & 0xFF))
}

private extension FileManager {
    func contentsOfDirectorySafely(at url: URL) -> [URL] {
        (try? contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil
        )) ?? []
    }
}
