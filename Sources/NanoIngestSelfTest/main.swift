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
            object["telegram"] = telegram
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
                migrated.telegram.chatID == "123456"
                    && !migrated.telegram.notifyOnSuccess
                    && migrated.telegram.notifyOnStaged
                    && !migrated.telegram.notifyOnFailure,
                "旧 Telegram 通知偏好没有保留"
            )
        }

        runner.run("新安装不会抢先请求通知") {
            try check(
                !AppConfiguration().notificationsEnabled,
                "新安装不应在用户操作前启用系统通知"
            )
        }

        runner.run("Nano 子文件夹自动定位到卷根目录") {
            let selected = URL(
                fileURLWithPath: "/Volumes/Osmo Nano/DCIM/DJI 001",
                isDirectory: true
            )
            let resolved = MountedVolumeResolver.root(
                containing: selected,
                mountedVolumeURLs: [
                    URL(fileURLWithPath: "/", isDirectory: true),
                    URL(
                        fileURLWithPath: "/Volumes/Osmo Nano",
                        isDirectory: true
                    ),
                    URL(
                        fileURLWithPath: "/Volumes/Osmo Nano Backup",
                        isDirectory: true
                    )
                ]
            )
            try check(
                resolved?.path == "/Volumes/Osmo Nano",
                "没有选择包含该文件夹的最长卷路径"
            )
        }

        runner.run("导入配置时丢弃与路径冲突的旧书签") {
            let configuredPath = "/Volumes/ExampleNAS/Imports"
            let reference = FolderReference(
                displayPath: configuredPath,
                bookmarkData: Data([0x01, 0x02, 0x03]),
                bookmarkPath: "/Volumes/PreviousNAS/Imports",
                logicalIdentity: "/Volumes/PreviousNAS/Imports"
            )
            let prepared = reference.preparedForImport()
            try check(
                prepared.displayPath == configuredPath,
                "导入后的显式路径被旧书签覆盖"
            )
            try check(
                prepared.bookmarkData == nil && prepared.bookmarkPath == nil,
                "与显式路径冲突的旧书签没有被移除"
            )
            try check(
                prepared.configurationIdentity == configuredPath,
                "修改目标后仍沿用了旧位置的去重身份"
            )
        }

        runner.run("书签解析到新挂载点时保持去重身份") {
            let originalPath = "/Volumes/ExampleNAS/Imports"
            let reference = FolderReference(
                displayPath: originalPath,
                bookmarkData: Data([0x04]),
                bookmarkPath: originalPath
            )
            let synchronized = reference.synchronized(
                to: URL(
                    fileURLWithPath: "/Volumes/ExampleNAS-1/Imports",
                    isDirectory: true
                )
            )
            try check(
                synchronized.displayPath == "/Volumes/ExampleNAS-1/Imports",
                "界面路径没有同步到书签解析结果"
            )
            try check(
                synchronized.configurationIdentity == originalPath,
                "挂载点变化导致去重身份变化"
            )
        }

        await runner.runAsync("事务直传与重复连接去重") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let sourceFolder = sourceRoot.appendingPathComponent(
                "DCIM/DJI 001",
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

            let database = ImportDatabase(
                baseURL: root.appendingPathComponent("Database")
            )
            let engine = TransferEngine(database: database)
            var profile = IngestProfile()
            profile.source.volumeName = "Osmo Nano"
            profile.source.volumeUUID = "TEST-UUID"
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

            let first = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in }
            )
            try check(first.count == 1, "首次导入事件数量错误")
            try check(first.first?.status == .imported, "首次导入未成功")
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

            let second = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in }
            )
            try check(second.isEmpty, "重复连接时没有正确去重")
        }

        await runner.runAsync("来源目录异常会明确失败") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let destination = root.appendingPathComponent(
                "Destination",
                isDirectory: true
            )
            let staging = root.appendingPathComponent("Staging", isDirectory: true)
            try FileManager.default.createDirectory(
                at: sourceRoot,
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
            profile.source.relativeFolders = ["DCIM/不存在"]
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

            let events = await engine.processVolume(
                descriptor,
                configuration: configuration,
                progress: { _ in }
            )
            try check(events.count == 1, "来源异常没有生成单独事件")
            try check(events.first?.status == .failed, "来源异常未标记失败")
            try check(
                events.first?.message.contains("没有找到配置的素材目录") == true,
                "来源异常信息不明确"
            )
        }

        await runner.runAsync("NAS 离线暂存与恢复补传") {
            let root = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: root) }
            let sourceRoot = root.appendingPathComponent("Nano", isDirectory: true)
            let sourceFolder = sourceRoot.appendingPathComponent(
                "DCIM/DJI 001",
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
