import AppKit
import Combine
import Foundation
import NanoIngestCore
import ServiceManagement
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var configuration: AppConfiguration {
        didSet {
            guard hasFinishedInitialization else { return }
            scheduleConfigurationSave()
            if oldValue.profiles != configuration.profiles {
                cancelAllPendingNoMediaEjects()
            }
            if Self.permissionSettingsChanged(
                from: oldValue,
                to: configuration
            ) {
                schedulePermissionRefresh()
            }
            if oldValue.autoConnectSMB != configuration.autoConnectSMB
                || oldValue.bonjourServiceName != configuration.bonjourServiceName {
                updateMonitoringForConfiguration()
            }
        }
    }
    @Published private(set) var ledgerRecords: [ImportLedgerRecord] = []
    @Published private(set) var mountedVolumes: [VolumeDescriptor] = []
    @Published private(set) var statusText = String(localized: "等待设备")
    @Published private(set) var detailText = String(localized: "连接并在 Osmo Nano 上选择文件传输")
    @Published private(set) var progress: TransferProgress?
    @Published private(set) var isWorking = false
    @Published private(set) var telegramStatusText = String(localized: "尚未测试")
    @Published private(set) var fullDiskAccess = PermissionCheck.checking()
    @Published private(set) var sourceAccess = PermissionCheck.checking()
    @Published private(set) var destinationAccess = PermissionCheck.checking()
    @Published private(set) var stagingAccess = PermissionCheck.checking()
    @Published private(set) var localNetworkAccess = PermissionCheck.notConfigured(
        String(localized: "未启用 NAS 自动发现")
    )
    @Published private(set) var notificationAccess = PermissionCheck.checking()
    @Published var showingPermissionSetup = false
    @Published var presentedError: String?

    var hasRequiredFullDiskAccess: Bool {
        fullDiskAccess.state == .granted
    }

    private let supportURL: URL
    private let configurationURL: URL
    private let database: ImportDatabase
    private let transferEngine: TransferEngine
    private var hasFinishedInitialization = false
    private var hasStarted = false
    private var monitoringStarted = false
    private var activeJobs = 0
    private var pendingSave: DispatchWorkItem?
    private var pendingPermissionRefresh: DispatchWorkItem?
    private var lastSMBConnectAttempt = Date.distantPast
    private var telegramNotifiedMountPaths = Set<String>()
    private var telegramSendTail: (
        id: UUID,
        task: Task<Void, Never>
    )?
    private var pendingNoMediaEjects: [
        String: (token: UUID, task: Task<Void, Never>)
    ] = [:]

    private lazy var volumeMonitor = VolumeMonitor(
        mountHandler: { [weak self] descriptor in
            Task { @MainActor [weak self] in
                self?.handleMount(descriptor)
            }
        },
        unmountHandler: { [weak self] url in
            Task { @MainActor [weak self] in
                self?.handleUnmount(url)
            }
        }
    )
    private lazy var bonjourMonitor = BonjourMonitor(
        serviceAppeared: { [weak self] serviceName in
            Task { @MainActor [weak self] in
                self?.bonjourServiceAppeared(serviceName)
            }
        },
        stateChanged: { [weak self] state in
            Task { @MainActor [weak self] in
                self?.bonjourStateChanged(state)
            }
        }
    )

    private init() {
        if let override = ProcessInfo.processInfo.environment[
            "NANOINGEST_DATA_DIR"
        ], !override.isEmpty {
            supportURL = URL(
                fileURLWithPath: override,
                isDirectory: true
            ).standardizedFileURL
        } else {
            supportURL = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0].appendingPathComponent("NanoIngest", isDirectory: true)
        }
        configurationURL = supportURL.appendingPathComponent("configuration.json")
        configuration = Self.loadConfiguration(from: configurationURL)
        database = ImportDatabase(baseURL: supportURL)
        transferEngine = TransferEngine(database: database)
        hasFinishedInitialization = true
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        let loginItemEnabled = SMAppService.mainApp.status == .enabled
        if configuration.launchAtLogin != loginItemEnabled {
            configuration.launchAtLogin = loginItemEnabled
        }
        refreshLedger()
        refreshPermissionStatus(showGuideIfNeeded: true)
    }

    func applicationBecameActive() {
        guard hasStarted else { return }
        refreshPermissionStatus()
    }

    func refreshPermissionStatus(showGuideIfNeeded: Bool = false) {
        fullDiskAccess = .checking(String(localized: "正在验证受保护目录读取能力…"))
        let fullDiskResult = PermissionSupport.checkFullDiskAccess()
        fullDiskAccess = fullDiskResult

        if fullDiskResult.state == .granted {
            refreshStaleFolderBookmarks()
            refreshFilePermissionStatus()
            startMonitoringIfNeeded()
            if !isWorking {
                statusText = String(localized: "等待设备")
                detailText = String(localized: "完全磁盘访问已就绪，等待 Nano 挂载事件")
            }
        } else {
            stopMonitoring()
            sourceAccess = .actionRequired(String(localized: "请先授予完全磁盘访问"))
            destinationAccess = .actionRequired(String(localized: "请先授予完全磁盘访问"))
            stagingAccess = .actionRequired(String(localized: "请先授予完全磁盘访问"))
            statusText = String(localized: "需要完全磁盘访问")
            detailText = String(localized: "自动导入已暂停；授权后返回应用并重新检查")
            if showGuideIfNeeded {
                showingPermissionSetup = true
            }
        }
        refreshNotificationPermission()
    }

    func openFullDiskAccessSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        )
    }

    func openFilesAndFoldersSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
        )
    }

    func openLocalNetworkSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork"
        )
    }

    func openNotificationSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        )
    }

    func revealApplication() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func scanNow() {
        guard hasRequiredFullDiskAccess, monitoringStarted else {
            showingPermissionSetup = true
            statusText = String(localized: "需要完全磁盘访问")
            detailText = String(localized: "授权通过前不会扫描或处理任何设备")
            return
        }
        statusText = String(localized: "检查已挂载设备")
        detailText = String(localized: "这是一次手动触发的扫描，不会启动定时轮询")
        volumeMonitor.scanMountedVolumes(force: true)
    }

    func addProfile() {
        var profile = IngestProfile()
        profile.name = String(localized: "新导入规则")
        profile.source.volumeName = ""
        configuration.profiles.append(profile)
    }

    func duplicateProfile(_ profileID: UUID) {
        guard var copy = configuration.profiles.first(where: { $0.id == profileID }) else {
            return
        }
        copy.id = UUID()
        copy.name += String(localized: " 副本")
        configuration.profiles.append(copy)
    }

    func removeProfile(_ profileID: UUID) {
        configuration.profiles.removeAll { $0.id == profileID }
        if configuration.profiles.isEmpty {
            configuration.profiles.append(IngestProfile())
        }
    }

    func chooseDestination(for profileID: UUID) {
        chooseFolder(title: String(localized: "选择传输目标文件夹")) { [weak self] reference in
            guard let self else { return }
            self.updateProfile(profileID) { $0.destination = reference }
            self.testDestination(for: profileID)
        }
    }

    func chooseStagingFolder() {
        chooseFolder(title: String(localized: "选择本地待传文件夹")) { [weak self] reference in
            guard let self else { return }
            self.configuration.stagingFolder = reference
            self.testStagingFolder()
        }
    }

    func pairSource(for profileID: UUID) {
        chooseFolder(title: String(localized: "选择 Nano 的 DCIM 文件夹")) { [weak self] reference in
            guard let self, let url = try? reference.resolvedURL() else { return }
            let values = try? url.resourceValues(forKeys: [
                .volumeNameKey,
                .volumeUUIDStringKey,
                .volumeIsRemovableKey
            ])
            self.updateProfile(profileID) { profile in
                profile.source.authorizationFolder = reference
                profile.source.volumeName = values?.volumeName ?? url.lastPathComponent
                profile.source.volumeUUID = values?.volumeUUIDString ?? ""
                if let removable = values?.volumeIsRemovable {
                    profile.source.requireRemovable = removable
                }
            }
            self.refreshPermissionStatus()
            if self.hasRequiredFullDiskAccess {
                self.volumeMonitor.scanMountedVolumes(force: true)
            }
        }
    }

    func testSourceAccess(for profileID: UUID) {
        guard requireFullDiskAccess() else { return }
        guard let profile = configuration.profiles.first(where: {
            $0.id == profileID
        }) else {
            return
        }
        sourceAccess = PermissionSupport.checkSource(
            profile.source.authorizationFolder,
            relativeFolders: profile.source.relativeFolders
        )
        if sourceAccess.state == .granted {
            statusText = String(localized: "Nano 读取测试成功")
            detailText = sourceAccess.detail
        } else {
            presentedError = sourceAccess.detail
        }
    }

    func testDestination(for profileID: UUID) {
        guard requireFullDiskAccess() else { return }
        guard let profile = configuration.profiles.first(where: { $0.id == profileID }) else {
            return
        }
        do {
            let url = try PermissionSupport.testWritableFolder(
                profile.destination,
                createIfMissing: false
            )
            destinationAccess = .granted(String(localized: "NAS 目标已通过实际写入和删除测试"))
            statusText = String(localized: "目标测试成功")
            detailText = String(localized: "NanoIngest 可以写入 \(url.path)")
        } catch {
            destinationAccess = .actionRequired(error.localizedDescription)
            presentedError = error.localizedDescription
        }
    }

    func testStagingFolder() {
        guard requireFullDiskAccess() else { return }
        do {
            let url = try PermissionSupport.testWritableFolder(
                configuration.stagingFolder,
                createIfMissing: true
            )
            stagingAccess = .granted(String(localized: "本地待传目录已通过实际写入和删除测试"))
            statusText = String(localized: "待传目录测试成功")
            detailText = String(localized: "NanoIngest 可以写入 \(url.path)")
        } catch {
            stagingAccess = .actionRequired(error.localizedDescription)
            presentedError = error.localizedDescription
        }
    }

    func connectSMB() {
        guard let url = normalizedSMBURL() else {
            presentedError = String(localized: "请先填写有效的 SMB 地址，例如 smb://nas.example/Media")
            return
        }
        guard !isConfiguredNASConnected(to: url) else {
            statusText = String(localized: "NAS 已连接")
            detailText = String(localized: "目标网络卷当前可用，不需要重新连接 SMB")
            return
        }
        requestSMBConnection(url)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            configuration.launchAtLogin = enabled
        } catch {
            configuration.launchAtLogin = SMAppService.mainApp.status == .enabled
            presentedError = String(localized: "无法修改登录项：\(error.localizedDescription)")
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        configuration.notificationsEnabled = enabled
        if enabled {
            notificationAccess = .checking(String(localized: "正在请求 macOS 通知权限…"))
            requestNotificationPermission()
        } else {
            refreshNotificationPermission()
        }
    }

    func requestNotificationAccess() {
        configuration.notificationsEnabled = true
        notificationAccess = .checking(String(localized: "正在请求 macOS 通知权限…"))
        requestNotificationPermission()
    }

    func setAutoConnectSMB(_ enabled: Bool) {
        configuration.autoConnectSMB = enabled
    }

    func clearTelegramToken() {
        configuration.telegram.botToken = ""
        telegramStatusText = String(localized: "Bot Token 已从应用配置中移除")
    }

    func testTelegram() {
        telegramStatusText = String(localized: "正在发送测试消息…")
        let token = configuration.telegram.botToken
        let chatID = configuration.telegram.chatID
        Task {
            do {
                let formatter = DateFormatter()
                formatter.dateStyle = .medium
                formatter.timeStyle = .medium
                try await TelegramClient.sendMessage(
                    token: token,
                    chatID: chatID,
                    text: String(localized: """
                    ✅ NanoIngest Telegram 通知测试成功
                    这台 Mac 已可以通过此机器人发送导入状态。
                    时间：\(formatter.string(from: Date()))
                    """)
                )
                await MainActor.run {
                    self.telegramStatusText = String(localized: "测试消息发送成功")
                }
            } catch {
                await MainActor.run {
                    self.telegramStatusText = error.localizedDescription
                    self.presentedError = error.localizedDescription
                }
            }
        }
    }

    func requestRetransfer(recordIDs: Set<UUID>) {
        guard !recordIDs.isEmpty else { return }
        Task {
            do {
                let count = try await database.requestRetry(
                    recordIDs: recordIDs
                )
                ledgerRecords = await database.ledgerSnapshot()
                statusText = String(localized: "已请求重新传输")
                detailText = String(localized: "\(count) 个文件将在对应 Nano 下次连接时原子覆盖原目标")
            } catch {
                presentedError = error.localizedDescription
            }
        }
    }

    func cancelRetransfer(recordIDs: Set<UUID>) {
        guard !recordIDs.isEmpty else { return }
        Task {
            do {
                let count = try await database.cancelRetry(
                    recordIDs: recordIDs
                )
                ledgerRecords = await database.ledgerSnapshot()
                statusText = String(localized: "已取消重新传输")
                detailText = String(localized: "\(count) 条账本记录已恢复正常去重")
            } catch {
                presentedError = error.localizedDescription
            }
        }
    }

    func removeLedgerRecords(recordIDs: Set<UUID>) {
        guard !recordIDs.isEmpty else { return }
        Task {
            do {
                let count = try await database.removeRecords(
                    recordIDs: recordIDs
                )
                ledgerRecords = await database.ledgerSnapshot()
                statusText = String(localized: "已修改导入账本")
                detailText = String(localized: "移除了 \(count) 条记录；没有删除任何素材文件")
            } catch {
                presentedError = error.localizedDescription
            }
        }
    }

    func retryStagingNow() {
        guard requireFullDiskAccess() else { return }
        flushStaging()
    }

    func resetToInitialState() {
        guard !isWorking else {
            presentedError = String(localized: "传输进行中，完成后才能重置 NanoIngest")
            return
        }

        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            presentedError = String(localized: "无法关闭登录项，重置已取消：\(error.localizedDescription)")
            return
        }

        stopMonitoring()
        pendingSave?.cancel()
        pendingPermissionRefresh?.cancel()

        Task {
            do {
                try await database.reset()
                let initialConfiguration = AppConfiguration()
                try Self.saveConfiguration(
                    initialConfiguration,
                    to: configurationURL
                )
                configuration = initialConfiguration
                ledgerRecords = []
                mountedVolumes = []
                telegramNotifiedMountPaths.removeAll()
                progress = nil
                telegramStatusText = String(localized: "尚未测试")
                statusText = String(localized: "NanoIngest 已重置")
                detailText = String(localized: "设置和导入账本已清空，所有素材文件均已保留")
                presentedError = nil
                refreshPermissionStatus()
            } catch {
                presentedError = String(localized: "无法重置 NanoIngest：\(error.localizedDescription)")
                refreshPermissionStatus()
            }
        }
    }

    func revealSupportFolder() {
        try? FileManager.default.createDirectory(
            at: supportURL,
            withIntermediateDirectories: true
        )
        NSWorkspace.shared.activateFileViewerSelecting([supportURL])
    }

    func exportConfiguration() {
        let panel = NSSavePanel()
        panel.title = String(localized: "导出 NanoIngest 设置")
        panel.message = String(localized: "导出文件可能含有明文 Telegram 令牌、聊天 ID、文件夹路径和访问书签。请仅在可信的位置保存，切勿上传到公开问题或代码仓库。")
        panel.nameFieldStringValue = "NanoIngest-configuration.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(configuration).write(to: url, options: .atomic)
        } catch {
            presentedError = String(localized: "无法导出设置：\(error.localizedDescription)")
        }
    }

    func importConfiguration() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "导入 NanoIngest 设置")
        panel.prompt = String(localized: "导入")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let imported = try JSONDecoder().decode(
                AppConfiguration.self,
                from: data
            )
            configuration = imported
            statusText = String(localized: "设置已导入")
            detailText = String(localized: "请检查文件夹权限和卷匹配信息")
        } catch {
            presentedError = String(localized: "无法导入设置：\(error.localizedDescription)")
        }
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }

    private func handleMount(_ descriptor: VolumeDescriptor) {
        guard hasRequiredFullDiskAccess, monitoringStarted else { return }
        cancelPendingNoMediaEject(for: descriptor.mountURL)

        if let index = mountedVolumes.firstIndex(where: {
            $0.mountURL.standardizedFileURL == descriptor.mountURL.standardizedFileURL
        }) {
            mountedVolumes[index] = descriptor
        } else {
            mountedVolumes.append(descriptor)
            mountedVolumes.sort { $0.volumeName < $1.volumeName }
        }

        if descriptor.isNetwork {
            if let smbURL = normalizedSMBURL(),
               isConfiguredNASConnected(to: smbURL) {
                lastSMBConnectAttempt = .distantPast
            }
            statusText = String(localized: "检测到网络卷")
            detailText = descriptor.mountURL.path
            flushStaging()
            return
        }

        let matchingProfiles = configuration.profiles.filter {
            profileLikelyMatches($0, descriptor)
        }
        guard !matchingProfiles.isEmpty else {
            statusText = String(localized: "检测到设备，但未匹配导入规则")
            detailText =
                String(localized: "\(descriptor.volumeName)（UUID：\(descriptor.volumeUUID.isEmpty ? String(localized: "不可用") : descriptor.volumeUUID)）；请检查规则中的卷名和 UUID")
            flushStaging()
            return
        }

        sendTelegramDeviceConnectedNotification(
            descriptor: descriptor,
            matchingProfiles: matchingProfiles
        )
        if configuration.autoConnectSMB {
            connectSMBIfNeeded()
        }
        beginJob()
        statusText = String(localized: "正在检查 \(descriptor.volumeName)")
        detailText = String(localized: "确认是否存在需要传输的新素材")
        let snapshot = configuration
        Task {
            let exactMatchingProfileIDs = await transferEngine
                .matchingProfileIDs(
                    for: descriptor,
                    configuration: snapshot
                )
            let events = await transferEngine.processVolume(
                descriptor,
                configuration: snapshot,
                progress: progressHandler(),
                onTransferStarted: { [weak self = self] context in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.statusText = String(localized: "开始传输 \(context.filename)")
                        self.detailText = String(localized: "已确认新素材，正在执行传输任务")
                        self.sendTelegramStartNotification(context: context)
                    }
                }
            )
            let flushed = await transferEngine.flushStaging(
                configuration: snapshot,
                progress: progressHandler(),
                onTransferStarted: { [weak self = self] context in
                    Task { @MainActor [weak self] in
                        self?.sendTelegramStagingFlushStartNotification(
                            context: context
                        )
                    }
                }
            )
            await MainActor.run {
                let exactMatchingProfiles = snapshot.profiles.filter {
                    exactMatchingProfileIDs.contains($0.id)
                }
                self.finishJob(
                    events: events + flushed,
                    ingestEvents: events,
                    flushEvents: flushed
                )
                self.autoEjectIfAppropriate(
                    descriptor: descriptor,
                    matchingProfiles: exactMatchingProfiles,
                    events: events
                )
                self.scheduleNoMediaEjectIfAppropriate(
                    descriptor: descriptor,
                    matchingProfiles: exactMatchingProfiles,
                    events: events
                )
            }
        }
    }

    private func flushStaging() {
        guard hasRequiredFullDiskAccess, monitoringStarted else { return }
        beginJob()
        let snapshot = configuration
        Task {
            let events = await transferEngine.flushStaging(
                configuration: snapshot,
                progress: progressHandler(),
                onTransferStarted: { [weak self = self] context in
                    Task { @MainActor [weak self] in
                        self?.sendTelegramStagingFlushStartNotification(
                            context: context
                        )
                    }
                }
            )
            await MainActor.run {
                self.finishJob(
                    events: events,
                    flushEvents: events
                )
            }
        }
    }

    private func progressHandler() -> TransferEngine.ProgressHandler {
        { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.progress = progress
                self?.statusText = String(localized: "正在传输 \(progress.filename)")
                let formatter = ByteCountFormatter()
                formatter.countStyle = .file
                self?.detailText = "\(formatter.string(fromByteCount: progress.completedBytes)) / \(formatter.string(fromByteCount: progress.totalBytes))"
            }
        }
    }

    private func beginJob() {
        activeJobs += 1
        isWorking = true
    }

    private func finishJob(
        events: [TransferEvent],
        ingestEvents: [TransferEvent] = [],
        flushEvents: [TransferEvent] = []
    ) {
        activeJobs = max(0, activeJobs - 1)
        isWorking = activeJobs > 0
        progress = nil
        refreshLedger()
        if !events.isEmpty {
            let failures = events.filter { $0.status == .failed }
            if failures.isEmpty {
                let imported = events.filter { $0.status == .imported }.count
                let staged = events.filter { $0.status == .staged }.count
                statusText = String(localized: "处理完成")
                detailText = String(localized: "已导入 \(imported) 个，待传 \(staged) 个")
                sendNotification(
                    title: String(localized: "NanoIngest 处理完成"),
                    body: detailText
                )
            } else {
                statusText = String(localized: "处理完成，但有错误")
                detailText = failures.first?.message ?? String(localized: "请检查导入账本和当前配置")
                sendNotification(
                    title: String(localized: "NanoIngest 需要注意"),
                    body: detailText
                )
            }
        } else if !isWorking {
            statusText = String(localized: "等待设备")
            detailText = String(localized: "没有发现需要处理的新素材")
        }
        sendTelegramIngestNotifications(events: ingestEvents)
        sendTelegramStagingFlushResultNotification(events: flushEvents)
    }

    private func handleUnmount(_ url: URL) {
        let standardized = url.standardizedFileURL
        cancelPendingNoMediaEject(for: standardized)
        mountedVolumes.removeAll {
            $0.mountURL.standardizedFileURL == standardized
        }
        telegramNotifiedMountPaths.remove(standardized.path)
    }

    private func refreshLedger() {
        Task {
            ledgerRecords = await database.ledgerSnapshot()
        }
    }

    private func autoEjectIfAppropriate(
        descriptor: VolumeDescriptor,
        matchingProfiles: [IngestProfile],
        events: [TransferEvent]
    ) {
        let autoEjectIDs = Set(
            matchingProfiles.filter(\.autoEject).map(\.id)
        )
        guard !autoEjectIDs.isEmpty else { return }
        let relevant = events.filter { autoEjectIDs.contains($0.profileID) }
        guard !relevant.isEmpty,
              !relevant.contains(where: { $0.status == .failed }) else {
            return
        }

        ejectDevice(
            descriptor,
            telegramReason: String(localized: "传输已完成")
        )
    }

    private func scheduleNoMediaEjectIfAppropriate(
        descriptor: VolumeDescriptor,
        matchingProfiles: [IngestProfile],
        events: [TransferEvent]
    ) {
        guard events.isEmpty,
              !matchingProfiles.isEmpty,
              matchingProfiles.allSatisfy(\.autoEjectWhenNoMedia) else {
            return
        }

        let standardized = descriptor.mountURL.standardizedFileURL
        let mountPath = standardized.path
        let profileIDs = Set(matchingProfiles.map(\.id))
        cancelPendingNoMediaEject(for: standardized)

        statusText = String(localized: "没有需要传输的媒体")
        detailText = String(localized: "将在 10 秒后安全弹出 \(descriptor.volumeName)")

        let token = UUID()
        let task = Task { @MainActor [weak self] in
            do {
                try await Task<Never, Never>.sleep(
                    nanoseconds: 10_000_000_000
                )
            } catch {
                return
            }
            guard let self,
                  self.pendingNoMediaEjects[mountPath]?.token == token else {
                return
            }

            let currentConfiguration = self.configuration
            let currentMatchingProfileIDs = await self.transferEngine
                .matchingProfileIDs(
                    for: descriptor,
                    configuration: currentConfiguration
                )
            guard self.pendingNoMediaEjects[mountPath]?.token == token,
                  self.configuration == currentConfiguration else {
                return
            }
            self.pendingNoMediaEjects.removeValue(forKey: mountPath)
            let isStillMounted = self.mountedVolumes.contains {
                $0.mountURL.standardizedFileURL == standardized
            }
            let currentProfiles = currentConfiguration.profiles.filter {
                currentMatchingProfileIDs.contains($0.id)
            }
            guard isStillMounted,
                  currentMatchingProfileIDs == profileIDs,
                  currentProfiles.allSatisfy(\.autoEjectWhenNoMedia) else {
                return
            }
            self.ejectDevice(
                descriptor,
                telegramReason: String(localized: "没有需要传输的媒体")
            )
        }
        pendingNoMediaEjects[mountPath] = (token, task)
    }

    private func ejectDevice(
        _ descriptor: VolumeDescriptor,
        telegramReason: String
    ) {
        volumeMonitor.eject(descriptor.mountURL) { [weak self] error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.presentedError = String(localized: "自动弹出失败：\(error)")
                } else {
                    self?.statusText = String(localized: "设备已安全弹出")
                    self?.detailText = descriptor.volumeName
                    self?.sendTelegramSafeEjectNotification(
                        descriptor: descriptor,
                        reason: telegramReason
                    )
                }
            }
        }
    }

    private func cancelPendingNoMediaEject(for url: URL) {
        let mountPath = url.standardizedFileURL.path
        pendingNoMediaEjects.removeValue(forKey: mountPath)?.task.cancel()
    }

    private func cancelAllPendingNoMediaEjects() {
        pendingNoMediaEjects.values.forEach { $0.task.cancel() }
        pendingNoMediaEjects.removeAll()
    }

    private func profileLikelyMatches(
        _ profile: IngestProfile,
        _ descriptor: VolumeDescriptor
    ) -> Bool {
        guard profile.enabled else { return false }
        let source = profile.source
        if !source.volumeUUID.isEmpty {
            return source.volumeUUID.caseInsensitiveCompare(
                descriptor.volumeUUID
            ) == .orderedSame
        }
        if !source.volumeName.isEmpty {
            return source.volumeName.caseInsensitiveCompare(
                descriptor.volumeName
            ) == .orderedSame
        }
        return false
    }

    private func bonjourServiceAppeared(_ serviceName: String) {
        localNetworkAccess = .granted(String(localized: "Bonjour 已发现本地网络中的 SMB 服务"))
        statusText = String(localized: "检测到 \(serviceName)")
        detailText = String(localized: "SMB 服务已出现，正在处理待传任务")
        if configuration.autoConnectSMB {
            connectSMBIfNeeded()
        }
        flushStaging()
    }

    private func bonjourStateChanged(_ state: BonjourMonitor.State) {
        switch state {
        case .idle:
            localNetworkAccess = configuration.autoConnectSMB
                ? .checking(String(localized: "等待启动 Bonjour"))
                : .notConfigured(String(localized: "未启用 NAS 自动发现"))
        case .ready:
            localNetworkAccess = .granted(String(localized: "本地网络权限可用，Bonjour 正在监听"))
        case .waiting(let message):
            localNetworkAccess = .actionRequired(
                String(localized: "Bonjour 正在等待：\(message)。请检查本地网络权限")
            )
        case .failed(let message):
            localNetworkAccess = .actionRequired(
                String(localized: "Bonjour 无法启动：\(message)")
            )
        }
    }

    private func connectSMBIfNeeded() {
        guard configuration.autoConnectSMB,
              let url = normalizedSMBURL(),
              !isConfiguredNASConnected(to: url),
              Date().timeIntervalSince(lastSMBConnectAttempt) > 30 else {
            return
        }
        requestSMBConnection(url)
    }

    private func requestSMBConnection(_ url: URL) {
        lastSMBConnectAttempt = Date()
        NSWorkspace.shared.open(url)
        statusText = String(localized: "正在请求连接 NAS")
        detailText = url.absoluteString
    }

    private func isConfiguredNASConnected(to smbURL: URL) -> Bool {
        for profile in configuration.profiles
        where profile.enabled && profile.destination.isConfigured {
            guard let resolution = try? profile.destination.resolve() else {
                continue
            }
            let destination = resolution.url.standardizedFileURL
            let scoped = destination.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    destination.stopAccessingSecurityScopedResource()
                }
            }

            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(
                atPath: destination.path,
                isDirectory: &isDirectory
            ), isDirectory.boolValue,
            let values = try? destination.resourceValues(
                forKeys: [.volumeIsLocalKey]
            ), values.volumeIsLocal == false else {
                continue
            }

            // A configured destination that is reachable on a network volume is
            // authoritative even if macOS reports the server by another alias.
            return true
        }

        guard let expected = smbShareIdentity(smbURL) else { return false }
        let keys: [URLResourceKey] = [
            .volumeIsLocalKey,
            .volumeURLForRemountingKey
        ]
        let mountedVolumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) ?? []
        return mountedVolumes.contains { volume in
            guard let values = try? volume.resourceValues(
                forKeys: Set(keys)
            ), values.volumeIsLocal == false,
            let remountURL = values.volumeURLForRemounting,
            let mounted = smbShareIdentity(remountURL) else {
                return false
            }
            return mounted == expected
        }
    }

    private func smbShareIdentity(_ url: URL) -> String? {
        guard url.scheme?.caseInsensitiveCompare("smb") == .orderedSame,
              let decodedHost = url.host?.removingPercentEncoding,
              let encodedShare = url.path
                .split(separator: "/", omittingEmptySubsequences: true)
                .first,
              let decodedShare = String(encodedShare).removingPercentEncoding else {
            return nil
        }
        var host = decodedHost.lowercased()
        let share = decodedShare.lowercased()
        guard !host.isEmpty,
              !share.isEmpty else {
            return nil
        }
        if host.hasSuffix(".local") {
            host.removeLast(".local".count)
        }
        return "\(host)/\(share)"
    }

    private func normalizedSMBURL() -> URL? {
        let raw = configuration.smbURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let withScheme = raw.lowercased().hasPrefix("smb://")
            ? raw
            : "smb://\(raw)"
        guard let url = URL(string: withScheme), url.scheme == "smb" else {
            return nil
        }
        return url
    }

    private func refreshFilePermissionStatus() {
        let enabledProfiles = configuration.profiles.filter(\.enabled)
        sourceAccess = PermissionSupport.aggregate(
            enabledProfiles.map {
                PermissionSupport.checkSource(
                    $0.source.authorizationFolder,
                    relativeFolders: $0.source.relativeFolders
                )
            },
            empty: .notConfigured(String(localized: "没有启用的导入规则"))
        )
        destinationAccess = PermissionSupport.aggregate(
            enabledProfiles.map {
                PermissionSupport.checkDestination($0.destination)
            },
            empty: .notConfigured(String(localized: "没有启用的导入规则"))
        )
        stagingAccess = PermissionSupport.checkStaging(
            configuration.stagingFolder
        )
    }

    private func refreshStaleFolderBookmarks() {
        var updated = configuration
        for index in updated.profiles.indices {
            updated.profiles[index].source.authorizationFolder =
                refreshedFolderReference(
                    updated.profiles[index].source.authorizationFolder
                )
            updated.profiles[index].destination = refreshedFolderReference(
                updated.profiles[index].destination
            )
        }
        updated.stagingFolder = refreshedFolderReference(
            updated.stagingFolder
        )
        if updated != configuration {
            configuration = updated
        }
    }

    private func refreshedFolderReference(
        _ reference: FolderReference
    ) -> FolderReference {
        guard reference.bookmarkData != nil,
              let resolution = try? reference.resolve(),
              resolution.isStale else {
            return reference
        }
        let scoped = resolution.url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                resolution.url.stopAccessingSecurityScopedResource()
            }
        }
        return (try? FolderReference.make(from: resolution.url)) ?? reference
    }

    private func startMonitoringIfNeeded() {
        guard hasStarted, hasRequiredFullDiskAccess else { return }
        if !monitoringStarted {
            monitoringStarted = true
            volumeMonitor.start()
            volumeMonitor.scanMountedVolumes()
        }
        updateMonitoringForConfiguration()
    }

    private func stopMonitoring() {
        cancelAllPendingNoMediaEjects()
        guard monitoringStarted else {
            bonjourMonitor.stop()
            return
        }
        volumeMonitor.stop()
        bonjourMonitor.stop()
        monitoringStarted = false
        mountedVolumes = []
    }

    private func updateMonitoringForConfiguration() {
        guard hasStarted, monitoringStarted, hasRequiredFullDiskAccess else {
            bonjourMonitor.stop()
            if !configuration.autoConnectSMB {
                localNetworkAccess = .notConfigured(String(localized: "未启用 NAS 自动发现"))
            }
            return
        }
        if configuration.autoConnectSMB {
            let didStart = bonjourMonitor.start(
                serviceName: configuration.bonjourServiceName
            )
            if didStart {
                localNetworkAccess = .checking(String(localized: "正在启动 Bonjour…"))
            }
            bonjourMonitor.update(
                serviceName: configuration.bonjourServiceName
            )
        } else {
            bonjourMonitor.stop()
            localNetworkAccess = .notConfigured(String(localized: "未启用 NAS 自动发现"))
        }
    }

    private func openSystemSettingsPane(_ rawURL: String) {
        guard let url = URL(string: rawURL) else { return }
        NSWorkspace.shared.open(url)
    }

    private func requireFullDiskAccess() -> Bool {
        guard hasRequiredFullDiskAccess else {
            showingPermissionSetup = true
            statusText = String(localized: "需要完全磁盘访问")
            detailText = String(localized: "完成系统授权并重新检查后才能执行此操作")
            return false
        }
        return true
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
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = String(localized: "选择")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            completion(try FolderReference.make(from: url))
        } catch {
            presentedError = String(localized: "无法保存文件夹权限：\(error.localizedDescription)")
        }
    }

    private func scheduleConfigurationSave() {
        pendingSave?.cancel()
        let snapshot = configuration
        let url = configurationURL
        let workItem = DispatchWorkItem {
            do {
                try Self.saveConfiguration(snapshot, to: url)
            } catch {
                Task { @MainActor [weak self = self] in
                    self?.presentedError = String(localized: "无法保存设置：\(error.localizedDescription)")
                }
            }
        }
        pendingSave = workItem
        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + 0.35,
            execute: workItem
        )
    }

    private func schedulePermissionRefresh() {
        pendingPermissionRefresh?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshPermissionStatus()
            }
        }
        pendingPermissionRefresh = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.6,
            execute: workItem
        )
    }

    private static func loadConfiguration(from url: URL) -> AppConfiguration {
        guard let data = try? Data(contentsOf: url),
              let configuration = try? JSONDecoder().decode(
                AppConfiguration.self,
                from: data
              ) else {
            return AppConfiguration()
        }
        return configuration
    }

    nonisolated private static func saveConfiguration(
        _ configuration: AppConfiguration,
        to url: URL
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(configuration).write(to: url, options: .atomic)
    }

    private static func permissionSettingsChanged(
        from old: AppConfiguration,
        to new: AppConfiguration
    ) -> Bool {
        if old.stagingFolder != new.stagingFolder
            || old.notificationsEnabled != new.notificationsEnabled
            || old.autoConnectSMB != new.autoConnectSMB
            || old.profiles.count != new.profiles.count {
            return true
        }
        return zip(old.profiles, new.profiles).contains { oldProfile, newProfile in
            oldProfile.enabled != newProfile.enabled
                || oldProfile.source.authorizationFolder
                    != newProfile.source.authorizationFolder
                || oldProfile.source.relativeFolders
                    != newProfile.source.relativeFolders
                || oldProfile.destination != newProfile.destination
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound]
        ) { [weak self] granted, error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.notificationAccess = .actionRequired(
                        error.localizedDescription
                    )
                    self?.presentedError = error.localizedDescription
                } else if granted {
                    self?.notificationAccess = .granted(
                        String(localized: "macOS 通知已允许")
                    )
                } else {
                    self?.notificationAccess = .actionRequired(
                        String(localized: "macOS 通知已被拒绝；可在系统设置中重新允许")
                    )
                }
            }
        }
    }

    private func refreshNotificationPermission() {
        Task {
            let settings = await UNUserNotificationCenter.current()
                .notificationSettings()
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                notificationAccess = .granted(String(localized: "macOS 通知已允许"))
            case .denied:
                notificationAccess = .actionRequired(
                    String(localized: "macOS 通知已被拒绝；请在系统设置中重新允许")
                )
            case .notDetermined:
                notificationAccess = configuration.notificationsEnabled
                    ? .actionRequired(String(localized: "尚未请求通知权限；请关闭后重新开启通知开关"))
                    : .notConfigured(String(localized: "未启用 macOS 通知"))
            @unknown default:
                notificationAccess = .actionRequired(String(localized: "无法识别当前通知权限状态"))
            }
        }
    }

    private func sendNotification(title: String, body: String) {
        guard configuration.notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func sendTelegramDeviceConnectedNotification(
        descriptor: VolumeDescriptor,
        matchingProfiles: [IngestProfile]
    ) {
        let settings = configuration.telegram
        guard settings.enabled, settings.notifyOnDeviceConnected else { return }

        let mountPath = descriptor.mountURL.standardizedFileURL.path
        guard telegramNotifiedMountPaths.insert(mountPath).inserted else { return }

        let matchingProfileSummary = uniqueSummary(
            matchingProfiles.map(\.name),
            fallback: String(localized: "导入规则")
        )
        let lines = [
            String(localized: "🔌 NanoIngest 设备已连接"),
            String(localized: "设备：\(descriptor.volumeName)"),
            String(localized: "匹配规则：\(matchingProfileSummary)"),
            String(localized: "时间：\(telegramTimestamp())")
        ]
        sendTelegram(
            text: lines.joined(separator: "\n"),
            successStatus: String(localized: "设备连接通知发送成功")
        )
    }

    private func sendTelegramSafeEjectNotification(
        descriptor: VolumeDescriptor,
        reason: String
    ) {
        let settings = configuration.telegram
        guard settings.enabled, settings.notifyOnSafeEject else { return }

        let lines = [
            String(localized: "⏏️ NanoIngest 设备已安全弹出"),
            String(localized: "设备：\(descriptor.volumeName)"),
            String(localized: "原因：\(reason)"),
            String(localized: "时间：\(telegramTimestamp())")
        ]
        sendTelegram(
            text: lines.joined(separator: "\n"),
            successStatus: String(localized: "设备安全弹出通知发送成功")
        )
    }

    private func sendTelegramStartNotification(
        context: TransferStartContext
    ) {
        let settings = configuration.telegram
        guard settings.enabled, settings.notifyOnStart else { return }

        let task = context.isRequestedRetry
            ? String(localized: "重新传输账本中指定的素材")
            : String(localized: "导入新素材")
        let deviceName = compactTelegramField(
            context.sourceDeviceName,
            fallback: String(localized: "未知设备")
        )
        let profileName = compactTelegramField(
            context.profileName,
            fallback: String(localized: "导入规则")
        )
        let lines = [
            String(localized: "📥 NanoIngest 开始传输"),
            String(localized: "设备：\(deviceName)"),
            String(localized: "规则：\(profileName)"),
            String(localized: "任务：\(task)"),
            String(localized: "时间：\(telegramTimestamp())")
        ]
        sendTelegram(
            text: lines.joined(separator: "\n"),
            successStatus: String(localized: "开始传输通知发送成功")
        )
    }

    private func sendTelegramIngestNotifications(
        events: [TransferEvent]
    ) {
        let settings = configuration.telegram
        guard settings.enabled, !events.isEmpty else { return }

        let imported = events.filter { $0.status == .imported }
        let skipped = events.filter { $0.status == .skipped }
        let staged = events.filter { $0.status == .staged }
        let failures = events.filter { $0.status == .failed }

        if settings.notifyOnSuccess, !imported.isEmpty || !skipped.isEmpty {
            var lines = [
                String(localized: "✅ NanoIngest 传输完成"),
                String(localized: "设备：\(deviceSummary(events))"),
                String(localized: "规则：\(profileSummary(events))"),
                "",
                String(localized: "媒体日期：")
            ]
            let dateLines = mediaDateLines(events: imported)
            lines.append(contentsOf: dateLines.isEmpty ? [String(localized: "无新上传")] : dateLines)
            lines.append(contentsOf: [
                "",
                String(localized: "已上传：\(imported.count)"),
                String(localized: "已跳过：\(skipped.count)"),
                String(localized: "时间：\(telegramTimestamp())")
            ])
            sendTelegram(
                text: lines.joined(separator: "\n"),
                successStatus: String(localized: "传输完成通知发送成功")
            )
        }

        if settings.notifyOnStaged, !staged.isEmpty {
            var lines = [
                String(localized: "📦 NanoIngest 素材已进入待传区"),
                String(localized: "设备：\(deviceSummary(staged))"),
                String(localized: "规则：\(profileSummary(staged))"),
                "",
                String(localized: "原因：")
            ]
            lines.append(contentsOf: stagingReasonLines(events: staged))
            lines.append(contentsOf: [
                "",
                String(localized: "本次新增待传：\(staged.count)"),
                String(localized: "时间：\(telegramTimestamp())")
            ])
            sendTelegram(
                text: lines.joined(separator: "\n"),
                successStatus: String(localized: "待传区通知发送成功")
            )
        }

        if settings.notifyOnFailure, !failures.isEmpty {
            let headerLines = [
                String(localized: "⚠️ NanoIngest 处理异常"),
                String(localized: "设备：\(deviceSummary(events))"),
                String(localized: "规则：\(profileSummary(events))"),
                "",
                String(localized: "已上传：\(imported.count)"),
                String(localized: "待传：\(staged.count)"),
                String(localized: "失败：\(failures.count)"),
                "",
                String(localized: "错误明细：")
            ]
            let text = detailedTelegramMessage(
                headerLines: headerLines,
                detailLines: failureDetailLines(events: failures),
                footerLines: [
                    "",
                    String(localized: "时间：\(telegramTimestamp())")
                ]
            )
            sendTelegram(
                text: text,
                successStatus: String(localized: "处理异常通知发送成功")
            )
        }
    }

    private func sendTelegramStagingFlushStartNotification(
        context: TransferStartContext
    ) {
        let settings = configuration.telegram
        guard settings.enabled, settings.notifyOnStagingFlush else { return }

        let enabledProfileIDs = Set(
            configuration.profiles.filter(\.enabled).map(\.id)
        )
        let stagedRecords = ledgerRecords.filter {
            $0.status == .staged
                && enabledProfileIDs.contains($0.profileID)
        }
        let devices = stagedRecords.map(\.sourceDeviceName)
            + [context.sourceDeviceName]
        var destinations = stagedRecords.compactMap { record in
            configuration.profiles.first {
                $0.id == record.profileID
            }?.destination.displayPath
        }
        if let currentDestination = configuration.profiles.first(where: {
            $0.id == context.profileID
        })?.destination.displayPath {
            destinations.append(currentDestination)
        }
        let deviceNames = uniqueSummary(
            devices,
            fallback: String(localized: "未知设备")
        )
        let destinationNames = uniqueSummary(
            destinations,
            fallback: String(localized: "已配置的 NAS 目标")
        )
        let lines = [
            String(localized: "🔄 NanoIngest 开始补传"),
            String(localized: "设备：\(deviceNames)"),
            String(localized: "待传文件：\(max(context.pendingFileCount, 1))"),
            String(localized: "目标：\(destinationNames)"),
            String(localized: "时间：\(telegramTimestamp())")
        ]
        sendTelegram(
            text: lines.joined(separator: "\n"),
            successStatus: String(localized: "开始补传通知发送成功")
        )
    }

    private func sendTelegramStagingFlushResultNotification(
        events: [TransferEvent]
    ) {
        let settings = configuration.telegram
        guard settings.enabled,
              settings.notifyOnStagingFlush,
              !events.isEmpty else {
            return
        }

        let imported = events.filter { $0.status == .imported }
        let skipped = events.filter { $0.status == .skipped }
        let failures = events.filter { $0.status == .failed }
        var headerLines = [
            failures.isEmpty
                ? String(localized: "✅ NanoIngest 补传完成")
                : String(localized: "⚠️ NanoIngest 补传异常"),
            String(localized: "设备：\(deviceSummary(events))"),
            "",
            String(localized: "媒体日期：")
        ]
        let dateLines = mediaDateLines(events: imported)
        headerLines.append(
            contentsOf: dateLines.isEmpty ? [String(localized: "无成功补传")] : dateLines
        )
        headerLines.append(contentsOf: [
            "",
            String(localized: "已补传：\(imported.count)"),
            String(localized: "已跳过：\(skipped.count)")
        ])

        let text: String
        if failures.isEmpty {
            headerLines.append(String(localized: "时间：\(telegramTimestamp())"))
            text = headerLines.joined(separator: "\n")
        } else {
            headerLines.append(String(localized: "失败：\(failures.count)"))
            headerLines.append("")
            headerLines.append(String(localized: "错误明细："))
            text = detailedTelegramMessage(
                headerLines: headerLines,
                detailLines: failureDetailLines(events: failures),
                footerLines: [
                    "",
                    String(localized: "时间：\(telegramTimestamp())")
                ]
            )
        }
        sendTelegram(
            text: text,
            successStatus: failures.isEmpty
                ? String(localized: "补传完成通知发送成功")
                : String(localized: "补传异常通知发送成功")
        )
    }

    private func mediaDateLines(events: [TransferEvent]) -> [String] {
        var counts: [String: Int] = [:]
        var labels: [String: String] = [:]

        for event in events {
            guard let mediaDate = event.mediaDate else { continue }
            let timeZone = TimeZone(
                identifier: event.mediaTimeZoneIdentifier
            ) ?? .current
            let calendar = Calendar(identifier: .gregorian)
            let components = calendar.dateComponents(
                in: timeZone,
                from: mediaDate
            )
            guard let year = components.year,
                  let month = components.month,
                  let day = components.day else {
                continue
            }
            let key = String(
                format: "%04d-%02d-%02d",
                year,
                month,
                day
            )
            counts[key, default: 0] += 1
            // A year is a label. Numeric interpolation would add locale-specific grouping.
            labels[key] = String(localized: "\(String(year))年\(month)月\(day)日")
        }

        return counts.keys.sorted().map { key in
            String(localized: "\(labels[key] ?? key)：\(counts[key] ?? 0)")
        }
    }

    private func stagingReasonLines(
        events: [TransferEvent]
    ) -> [String] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for event in events {
            let reason = compactTelegramField(
                event.message,
                fallback: String(localized: "未提供原因")
            )
            if counts[reason] == nil {
                order.append(reason)
            }
            counts[reason, default: 0] += 1
        }
        return order.map { String(localized: "\($0)：\(counts[$0] ?? 0)") }
    }

    private func failureDetailLines(
        events: [TransferEvent]
    ) -> [String] {
        events.enumerated().map { index, event in
            let filename = URL(
                fileURLWithPath: event.sourcePath
            ).lastPathComponent
            let subject: String
            if event.byteCount > 0, !filename.isEmpty {
                subject = compactTelegramField(
                    filename,
                    fallback: String(localized: "未知文件")
                )
            } else {
                let ruleName = compactTelegramField(
                    event.profileName,
                    fallback: String(localized: "导入规则")
                )
                subject = String(localized: "规则“\(ruleName)”")
            }
            let message = truncatedTelegramField(
                compactTelegramField(
                    event.message,
                    fallback: String(localized: "未提供错误原因")
                ),
                maximumCount: 700
            )
            return String(localized: "\(index + 1). \(subject)：\(message)")
        }
    }

    private func detailedTelegramMessage(
        headerLines: [String],
        detailLines: [String],
        footerLines: [String]
    ) -> String {
        let maximumCount = 3_900
        var included: [String] = []

        for detail in detailLines {
            let candidateDetails = included + [detail]
            let omittedCount = detailLines.count - candidateDetails.count
            let candidate = (
                headerLines
                    + candidateDetails
                    + (omittedCount > 0
                        ? [String(localized: "另有 \(omittedCount) 条错误因消息长度限制未列出")]
                        : [])
                    + footerLines
            ).joined(separator: "\n")
            guard candidate.count <= maximumCount else { break }
            included = candidateDetails
        }

        let omittedCount = detailLines.count - included.count
        let message = (
            headerLines
                + included
                + (omittedCount > 0
                    ? [String(localized: "另有 \(omittedCount) 条错误因消息长度限制未列出")]
                    : [])
                + footerLines
        ).joined(separator: "\n")
        return String(message.prefix(maximumCount))
    }

    private func deviceSummary(
        _ events: [TransferEvent]
    ) -> String {
        uniqueSummary(
            events.map(\.sourceDeviceName),
            fallback: String(localized: "未知设备")
        )
    }

    private func profileSummary(
        _ events: [TransferEvent]
    ) -> String {
        uniqueSummary(
            events.map(\.profileName),
            fallback: String(localized: "导入规则")
        )
    }

    private func uniqueSummary(
        _ values: [String],
        fallback: String
    ) -> String {
        var seen = Set<String>()
        let unique = values.compactMap { value -> String? in
            let compact = compactTelegramField(value, fallback: "")
            guard !compact.isEmpty, seen.insert(compact).inserted else {
                return nil
            }
            return compact
        }
        return unique.isEmpty ? fallback : unique.joined(separator: String(localized: "、"))
    }

    private func compactTelegramField(
        _ value: String,
        fallback: String
    ) -> String {
        let compact = value
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return compact.isEmpty ? fallback : compact
    }

    private func truncatedTelegramField(
        _ value: String,
        maximumCount: Int
    ) -> String {
        guard value.count > maximumCount else { return value }
        return "\(value.prefix(max(0, maximumCount - 1)))…"
    }

    private func telegramTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = String(localized: "yyyy年M月d日 HH:mm")
        return formatter.string(from: Date())
    }

    private func sendTelegram(
        text: String,
        successStatus: String
    ) {
        let settings = configuration.telegram
        guard settings.enabled else { return }

        let requestID = UUID()
        let precedingTask = telegramSendTail?.task
        let task = Task { @MainActor [weak self] in
            await precedingTask?.value
            guard let self else { return }
            defer {
                if self.telegramSendTail?.id == requestID {
                    self.telegramSendTail = nil
                }
            }
            do {
                try await TelegramClient.sendMessage(
                    token: settings.botToken,
                    chatID: settings.chatID,
                    text: text
                )
                self.telegramStatusText = successStatus
            } catch {
                self.telegramStatusText = error.localizedDescription
            }
        }
        telegramSendTail = (requestID, task)
    }
}
