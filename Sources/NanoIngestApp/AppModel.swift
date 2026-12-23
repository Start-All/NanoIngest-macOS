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
            guard hasFinishedInitialization, configurationIssue == nil, configuration != oldValue else { return }
            if oldValue.telegram != configuration.telegram { outbox.cancel() }
            scheduleConfigurationSave()
            guard hasStarted else { return }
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
                || oldValue.bonjourServiceName != configuration.bonjourServiceName
                || oldValue.smbURL != configuration.smbURL {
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
    private let settings: SettingsWriter
    @Published private(set) var configurationIssue: String?
    private let database: ImportDatabase
    private let transferEngine: TransferEngine
    private var hasFinishedInitialization = false
    private var hasStarted = false
    private var monitoringStarted = false
    private var activeJobs = 0
    private var pendingPermissionRefresh: DispatchWorkItem?
    private let networkShares = NetworkShares()
    private var connectionGate = ConnectionGate()
    private var detection: Task<Void, Never>?
    private var telegramNotifiedMountPaths = Set<String>()
    private let outbox = TelegramOutbox()
    private var composer: TelegramComposer { TelegramComposer(configuration.telegram) }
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

    init(dataDirectory: URL? = nil) {
        let override = ProcessInfo.processInfo.environment["NANOINGEST_DATA_DIR"].flatMap {
            $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true).standardizedFileURL
        }
        supportURL = dataDirectory ?? override ?? FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        )[0].appendingPathComponent("NanoIngest", isDirectory: true)
        let file = SettingsFile(url: supportURL.appendingPathComponent("configuration.json"))
        settings = SettingsWriter(file: file)
        do {
            configuration = try file.load()
        } catch {
            configuration = AppConfiguration()
            configurationIssue = String(localized: "原设置无法读取，已暂停自动导入并保留文件。请检查数据文件夹或导入备份。")
        }
        database = ImportDatabase(baseURL: supportURL)
        transferEngine = TransferEngine(database: database)
        hasFinishedInitialization = true
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        if let configurationIssue {
            presentedError = configurationIssue
            refreshLedger()
            return
        }
        let loginItemEnabled = SMAppService.mainApp.status == .enabled
        if configuration.launchAtLogin != loginItemEnabled {
            configuration.launchAtLogin = loginItemEnabled
        }
        refreshLedger()
        refreshPermissionStatus(showGuideIfNeeded: true)
    }

    func applicationBecameActive() {
        guard hasStarted, configurationIssue == nil else { return }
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
            self.suggestSMBIfNeeded()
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
        requestSMBConnection(manual: true)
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
        if enabled { suggestSMBIfNeeded() }
    }

    func clearTelegramToken() {
        configuration.telegram.botToken = ""
        telegramStatusText = String(localized: "Bot Token 已从应用配置中移除")
    }

    func testTelegram() {
        telegramStatusText = String(localized: "正在发送测试消息…")
        deliver(composer.test())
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
        pendingPermissionRefresh?.cancel()

        Task {
            do {
                try await database.reset()
                let initialConfiguration = AppConfiguration()
                try installConfiguration(initialConfiguration)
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
        panel.message = String(localized: "备份含有文件夹路径、访问书签和网络位置。请保存在可信位置，不要公开分享。")
        let includeSecrets = NSButton(checkboxWithTitle: String(localized: "包含明文 Telegram 令牌和聊天 ID"),
                                      target: nil, action: nil)
        includeSecrets.state = .off
        includeSecrets.sizeToFit()
        panel.accessoryView = includeSecrets
        panel.nameFieldStringValue = "NanoIngest-configuration.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try SettingsFile(url: url).export(configuration, includeTelegram: includeSecrets.state == .on)
        } catch {
            presentedError = String(localized: "无法导出设置：\(error.localizedDescription)")
        }
    }

    func importConfiguration() {
        guard !isWorking else { return }
        let panel = NSOpenPanel()
        panel.title = String(localized: "导入 NanoIngest 设置")
        panel.prompt = String(localized: "导入")
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var imported = try SettingsFile(url: url).read()
            let confirmation = NSAlert()
            confirmation.messageText = String(localized: "替换当前设置？")
            confirmation.informativeText = String(localized: "仅导入可信的设置文件。规则可能允许删除源文件、替换目标或向 Telegram 发送消息。导入不会更改系统登录项。")
            confirmation.addButton(withTitle: String(localized: "导入"))
            confirmation.addButton(withTitle: String(localized: "取消"))
            guard confirmation.runModal() == .alertFirstButtonReturn, !isWorking else { return }
            imported.launchAtLogin = configuration.launchAtLogin
            try installConfiguration(imported)
            statusText = String(localized: "设置已导入")
            detailText = String(localized: "请检查文件夹权限和卷匹配信息")
            if hasStarted { refreshPermissionStatus() }
        } catch {
            presentedError = String(localized: "无法导入设置：\(error.localizedDescription)")
        }
    }

    func installConfiguration(_ replacement: AppConfiguration) throws {
        try settings.replace(with: replacement)
        configurationIssue = nil
        configuration = replacement
    }

    func flushSettings() throws {
        try settings.flush()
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
            suggestSMBIfNeeded()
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

        if let notice = composer.connected(descriptor, profiles: matchingProfiles),
           telegramNotifiedMountPaths.insert(descriptor.mountURL.standardizedFileURL.path).inserted {
            deliver(notice)
        }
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
                        self.deliver(self.composer.start(context))
                    }
                }
            )
            let flushed = await transferEngine.flushStaging(
                configuration: snapshot,
                progress: progressHandler(),
                onTransferStarted: { [weak self = self] context in
                    Task { @MainActor [weak self] in
                        self?.announceResume(context)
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
                        self?.announceResume(context)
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
        let reports = composer
        for notice in reports.results(ingestEvents, resuming: false) + reports.results(flushEvents, resuming: true) {
            deliver(notice)
        }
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
                    if let self { self.deliver(self.composer.ejected(descriptor, reason: telegramReason)) }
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
        guard configuration.autoConnectSMB else { return }
        requestSMBConnection(manual: false)
    }

    private func suggestSMBIfNeeded() {
        guard configuration.autoConnectSMB, configuration.smbURL.isEmpty else { return }
        let profiles = configuration.profiles
        detection?.cancel()
        detection = Task {
            let suggestion = await networkShares.suggestedShare(in: profiles)
            guard !Task.isCancelled, configuration.autoConnectSMB, configuration.smbURL.isEmpty,
                  configuration.profiles == profiles, let suggestion else { return }
            configuration.smbURL = suggestion.url.absoluteString
        }
    }

    private func requestSMBConnection(manual: Bool) {
        guard let share = SMBShare(configuration.smbURL) else {
            if manual {
                presentedError = String(localized: "请先填写有效的 SMB 地址，例如 smb://nas.example/Media")
            }
            return
        }
        Task {
            let mounted = await networkShares.contains(share, profiles: configuration.profiles)
            guard manual || (monitoringStarted && configuration.autoConnectSMB),
                  share == SMBShare(configuration.smbURL) else { return }
            guard connectionGate.request(share, manual: manual, mounted: mounted) else {
                if manual && mounted {
                    statusText = String(localized: "NAS 已连接")
                    detailText = String(localized: "目标网络卷当前可用，不需要重新连接 SMB")
                }
                return
            }
            if NSWorkspace.shared.open(share.url) {
                statusText = String(localized: "正在请求连接 NAS")
                detailText = String(localized: "如需登录，请在访达中完成")
            } else if manual {
                presentedError = String(localized: "访达未能打开共享位置")
            }
        }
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
        guard hasStarted, configurationIssue == nil, hasRequiredFullDiskAccess else { return }
        if !monitoringStarted {
            monitoringStarted = true
            volumeMonitor.start()
            volumeMonitor.scanMountedVolumes()
            suggestSMBIfNeeded()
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
            let override = configuration.bonjourServiceName
            let name = SMBShare(configuration.smbURL)?.discoveryName(override: override) ?? override
            if bonjourMonitor.start(serviceName: name) {
                localNetworkAccess = .checking(String(localized: "正在启动 Bonjour…"))
            } else if name.isEmpty {
                localNetworkAccess = .notConfigured(String(localized: "请选择已挂载的共享文件夹，或填写 SMB 地址"))
            }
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
        settings.enqueue(configuration) { [weak self] message in
            self?.presentedError = String(localized: "无法保存设置：\(message)")
        }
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

    private func announceResume(_ context: TransferStartContext) {
        deliver(composer.resume(context, profiles: configuration.profiles, ledger: ledgerRecords))
    }

    private func deliver(_ notice: TelegramNotice?) {
        guard let notice else { return }
        outbox.enqueue(notice, using: configuration.telegram) { [weak self] result in
            switch result {
            case .success(let confirmation): self?.telegramStatusText = confirmation
            case .failure(let error):
                self?.telegramStatusText = error.localizedDescription
                if notice.isTest { self?.presentedError = error.localizedDescription }
            }
        }
    }
}
