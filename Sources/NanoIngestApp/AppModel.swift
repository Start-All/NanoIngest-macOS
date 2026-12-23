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
    @Published private(set) var history: [TransferEvent] = []
    @Published private(set) var mountedVolumes: [VolumeDescriptor] = []
    @Published private(set) var statusText = "等待设备"
    @Published private(set) var detailText = "连接并在 Osmo Nano 上选择文件传输"
    @Published private(set) var progress: TransferProgress?
    @Published private(set) var isWorking = false
    @Published private(set) var telegramStatusText = "尚未测试"
    @Published private(set) var fullDiskAccess = PermissionCheck.checking()
    @Published private(set) var sourceAccess = PermissionCheck.checking()
    @Published private(set) var destinationAccess = PermissionCheck.checking()
    @Published private(set) var stagingAccess = PermissionCheck.checking()
    @Published private(set) var localNetworkAccess = PermissionCheck.notConfigured(
        "未启用 NAS 自动发现"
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

    private lazy var volumeMonitor = VolumeMonitor(
        mountHandler: { [weak self] descriptor in
            Task { @MainActor [weak self] in
                self?.handleMount(descriptor)
            }
        },
        unmountHandler: { [weak self] url in
            Task { @MainActor [weak self] in
                self?.mountedVolumes.removeAll {
                    $0.mountURL.standardizedFileURL == url.standardizedFileURL
                }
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
        Task {
            history = await database.historySnapshot()
        }
        refreshPermissionStatus(showGuideIfNeeded: true)
    }

    func applicationBecameActive() {
        guard hasStarted else { return }
        refreshPermissionStatus()
    }

    func refreshPermissionStatus(showGuideIfNeeded: Bool = false) {
        fullDiskAccess = .checking("正在验证受保护目录读取能力…")
        let fullDiskResult = PermissionSupport.checkFullDiskAccess()
        fullDiskAccess = fullDiskResult

        if fullDiskResult.state == .granted {
            refreshStaleFolderBookmarks()
            refreshFilePermissionStatus()
            startMonitoringIfNeeded()
            if !isWorking {
                statusText = "等待设备"
                detailText = "完全磁盘访问已就绪，等待 Nano 挂载事件"
            }
        } else {
            stopMonitoring()
            sourceAccess = .actionRequired("请先授予完全磁盘访问")
            destinationAccess = .actionRequired("请先授予完全磁盘访问")
            stagingAccess = .actionRequired("请先授予完全磁盘访问")
            statusText = "需要完全磁盘访问"
            detailText = "自动导入已暂停；授权后返回应用并重新检查"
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
            statusText = "需要完全磁盘访问"
            detailText = "授权通过前不会扫描或处理任何设备"
            return
        }
        statusText = "检查已挂载设备"
        detailText = "这是一次手动触发的扫描，不会启动定时轮询"
        volumeMonitor.scanMountedVolumes(force: true)
    }

    func addProfile() {
        var profile = IngestProfile()
        profile.name = "新导入规则"
        profile.source.volumeName = ""
        configuration.profiles.append(profile)
    }

    func duplicateProfile(_ profileID: UUID) {
        guard var copy = configuration.profiles.first(where: { $0.id == profileID }) else {
            return
        }
        copy.id = UUID()
        copy.name += " 副本"
        configuration.profiles.append(copy)
    }

    func removeProfile(_ profileID: UUID) {
        configuration.profiles.removeAll { $0.id == profileID }
        if configuration.profiles.isEmpty {
            configuration.profiles.append(IngestProfile())
        }
    }

    func chooseDestination(for profileID: UUID) {
        chooseFolder(title: "选择传输目标文件夹") { [weak self] reference in
            guard let self else { return }
            self.updateProfile(profileID) { $0.destination = reference }
            self.testDestination(for: profileID)
        }
    }

    func chooseStagingFolder() {
        chooseFolder(title: "选择本地待传文件夹") { [weak self] reference in
            guard let self else { return }
            self.configuration.stagingFolder = reference
            self.testStagingFolder()
        }
    }

    func pairSource(for profileID: UUID) {
        chooseSourceVolume { [weak self] reference, volumeRoot, selectedURL in
            guard let self else { return }
            let values = try? volumeRoot.resourceValues(forKeys: [
                .volumeNameKey,
                .volumeUUIDStringKey,
                .volumeIsRemovableKey
            ])
            self.updateProfile(profileID) { profile in
                profile.source.authorizationFolder = reference
                profile.source.volumeName =
                    values?.volumeName ?? volumeRoot.lastPathComponent
                profile.source.volumeUUID = values?.volumeUUIDString ?? ""
                if let removable = values?.volumeIsRemovable {
                    profile.source.requireRemovable = removable
                }
            }
            self.refreshPermissionStatus()
            self.statusText = "Nano 配对完成"
            self.detailText = selectedURL.standardizedFileURL == volumeRoot
                ? "已保存设备卷根目录 \(volumeRoot.path)"
                : "已从所选子文件夹自动定位到卷根目录 \(volumeRoot.path)"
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
            statusText = "Nano 读取测试成功"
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
            destinationAccess = .granted("NAS 目标已通过实际写入和删除测试")
            statusText = "目标测试成功"
            detailText = "NanoIngest 可以写入 \(url.path)"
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
            stagingAccess = .granted("本地待传目录已通过实际写入和删除测试")
            statusText = "待传目录测试成功"
            detailText = "NanoIngest 可以写入 \(url.path)"
        } catch {
            stagingAccess = .actionRequired(error.localizedDescription)
            presentedError = error.localizedDescription
        }
    }

    func connectSMB() {
        guard let url = normalizedSMBURL() else {
            presentedError = "请先填写有效的 SMB 地址，例如 smb://nas.example/Media"
            return
        }
        lastSMBConnectAttempt = Date()
        NSWorkspace.shared.open(url)
        statusText = "正在请求连接 NAS"
        detailText = url.absoluteString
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
            presentedError = "无法修改登录项：\(error.localizedDescription)"
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        configuration.notificationsEnabled = enabled
        if enabled {
            notificationAccess = .checking("正在请求 macOS 通知权限…")
            requestNotificationPermission()
        } else {
            refreshNotificationPermission()
        }
    }

    func requestNotificationAccess() {
        configuration.notificationsEnabled = true
        notificationAccess = .checking("正在请求 macOS 通知权限…")
        requestNotificationPermission()
    }

    func setAutoConnectSMB(_ enabled: Bool) {
        configuration.autoConnectSMB = enabled
        if enabled {
            localNetworkAccess = .checking(
                "正在启动 Bonjour；macOS 可能显示本地网络权限请求"
            )
        } else {
            localNetworkAccess = .notConfigured("未启用 NAS 自动发现")
        }
        updateMonitoringForConfiguration()
    }

    func clearTelegramToken() {
        configuration.telegram.botToken = ""
        telegramStatusText = "Bot Token 已从应用配置中移除"
    }

    func testTelegram() {
        telegramStatusText = "正在发送测试消息…"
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
                    text: """
                    ✅ NanoIngest Telegram 通知测试成功
                    Mac mini 已可以通过此机器人发送导入状态。
                    时间：\(formatter.string(from: Date()))
                    """
                )
                await MainActor.run {
                    self.telegramStatusText = "测试消息发送成功"
                }
            } catch {
                await MainActor.run {
                    self.telegramStatusText = error.localizedDescription
                    self.presentedError = error.localizedDescription
                }
            }
        }
    }

    func clearHistory() {
        Task {
            do {
                try await database.clearHistory()
                history = []
            } catch {
                presentedError = error.localizedDescription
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
        panel.title = "导出 NanoIngest 设置"
        panel.nameFieldStringValue = "NanoIngest-configuration.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(configuration).write(to: url, options: .atomic)
        } catch {
            presentedError = "无法导出设置：\(error.localizedDescription)"
        }
    }

    func importConfiguration() {
        let panel = NSOpenPanel()
        panel.title = "导入 NanoIngest 设置"
        panel.prompt = "导入"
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
            ).preparedForImport()
            configuration = imported
            statusText = "设置已导入"
            detailText = "已校正路径与旧书签；请检查文件夹权限和卷匹配信息"
        } catch {
            presentedError = "无法导入设置：\(error.localizedDescription)"
        }
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }

    private func handleMount(_ descriptor: VolumeDescriptor) {
        guard hasRequiredFullDiskAccess, monitoringStarted else { return }

        if let index = mountedVolumes.firstIndex(where: {
            $0.mountURL.standardizedFileURL == descriptor.mountURL.standardizedFileURL
        }) {
            mountedVolumes[index] = descriptor
        } else {
            mountedVolumes.append(descriptor)
            mountedVolumes.sort { $0.volumeName < $1.volumeName }
        }

        if descriptor.isNetwork {
            statusText = "检测到网络卷"
            detailText = descriptor.mountURL.path
            flushStaging()
            return
        }

        let matchingProfiles = configuration.profiles.filter {
            profileLikelyMatches($0, descriptor)
        }
        guard !matchingProfiles.isEmpty else {
            flushStaging()
            return
        }

        if configuration.autoConnectSMB {
            connectSMBIfNeeded()
        }
        beginJob()
        sendTelegramStartNotification(
            descriptor: descriptor,
            matchingProfiles: matchingProfiles
        )
        statusText = "正在处理 \(descriptor.volumeName)"
        detailText = "读取素材并应用导入规则"
        let snapshot = configuration
        Task {
            let events = await transferEngine.processVolume(
                descriptor,
                configuration: snapshot,
                progress: progressHandler()
            )
            let flushed = await transferEngine.flushStaging(
                configuration: snapshot,
                progress: progressHandler()
            )
            await MainActor.run {
                self.finishJob(events: events + flushed)
                self.autoEjectIfAppropriate(
                    descriptor: descriptor,
                    matchingProfiles: matchingProfiles,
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
                progress: progressHandler()
            )
            await MainActor.run {
                self.finishJob(events: events)
            }
        }
    }

    private func progressHandler() -> TransferEngine.ProgressHandler {
        { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.progress = progress
                self?.statusText = "正在传输 \(progress.filename)"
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

    private func finishJob(events: [TransferEvent]) {
        activeJobs = max(0, activeJobs - 1)
        isWorking = activeJobs > 0
        progress = nil
        if !events.isEmpty {
            history = events.reversed() + history
            history = Array(history.prefix(500))
            let failures = events.filter { $0.status == .failed }
            if failures.isEmpty {
                let imported = events.filter { $0.status == .imported }.count
                let staged = events.filter { $0.status == .staged }.count
                statusText = "处理完成"
                detailText = "已导入 \(imported) 个，待传 \(staged) 个"
                sendNotification(
                    title: "NanoIngest 处理完成",
                    body: detailText
                )
                sendTelegramNotification(events: events)
            } else {
                statusText = "处理完成，但有错误"
                detailText = failures.first?.message ?? "请查看历史记录"
                sendNotification(
                    title: "NanoIngest 需要注意",
                    body: detailText
                )
                sendTelegramNotification(events: events)
            }
        } else if !isWorking {
            statusText = "等待设备"
            detailText = "没有发现需要处理的新素材"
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

        volumeMonitor.eject(descriptor.mountURL) { [weak self] error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.presentedError = "自动弹出失败：\(error)"
                } else {
                    self?.statusText = "设备已安全弹出"
                    self?.detailText = descriptor.volumeName
                }
            }
        }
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
        localNetworkAccess = .granted("Bonjour 已发现本地网络中的 SMB 服务")
        statusText = "检测到 \(serviceName)"
        detailText = "SMB 服务已出现，正在处理待传任务"
        if configuration.autoConnectSMB {
            connectSMBIfNeeded()
        }
        flushStaging()
    }

    private func bonjourStateChanged(_ state: BonjourMonitor.State) {
        switch state {
        case .idle:
            localNetworkAccess = configuration.autoConnectSMB
                ? .checking("等待启动 Bonjour")
                : .notConfigured("未启用 NAS 自动发现")
        case .ready:
            localNetworkAccess = .granted("本地网络权限可用，Bonjour 正在监听")
        case .waiting(let message):
            localNetworkAccess = .actionRequired(
                "Bonjour 正在等待：\(message)。请检查本地网络权限"
            )
        case .failed(let message):
            localNetworkAccess = .actionRequired(
                "Bonjour 无法启动：\(message)"
            )
        }
    }

    private func connectSMBIfNeeded() {
        guard configuration.autoConnectSMB,
              Date().timeIntervalSince(lastSMBConnectAttempt) > 30,
              let url = normalizedSMBURL() else {
            return
        }
        lastSMBConnectAttempt = Date()
        NSWorkspace.shared.open(url)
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
            empty: .notConfigured("没有启用的导入规则")
        )
        destinationAccess = PermissionSupport.aggregate(
            enabledProfiles.map {
                PermissionSupport.checkDestination($0.destination)
            },
            empty: .notConfigured("没有启用的导入规则")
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
              let resolution = try? reference.resolve() else {
            return reference
        }
        let scoped = resolution.url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                resolution.url.stopAccessingSecurityScopedResource()
            }
        }
        let refreshedBookmark: Data?
        if resolution.isStale {
            refreshedBookmark = try? resolution.url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } else {
            refreshedBookmark = nil
        }
        return reference.synchronized(
            to: resolution.url,
            refreshedBookmarkData: refreshedBookmark
        )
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
                localNetworkAccess = .notConfigured("未启用 NAS 自动发现")
            }
            return
        }
        if configuration.autoConnectSMB {
            localNetworkAccess = .checking("正在启动 Bonjour…")
            bonjourMonitor.start(
                serviceName: configuration.bonjourServiceName
            )
            bonjourMonitor.update(
                serviceName: configuration.bonjourServiceName
            )
        } else {
            bonjourMonitor.stop()
            localNetworkAccess = .notConfigured("未启用 NAS 自动发现")
        }
    }

    private func openSystemSettingsPane(_ rawURL: String) {
        guard let url = URL(string: rawURL) else { return }
        NSWorkspace.shared.open(url)
    }

    private func requireFullDiskAccess() -> Bool {
        guard hasRequiredFullDiskAccess else {
            showingPermissionSetup = true
            statusText = "需要完全磁盘访问"
            detailText = "完成系统授权并重新检查后才能执行此操作"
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
        panel.message =
            "选择具体文件夹；如果无法点选当前共享或外置卷的根目录，请进入该位置后使用下方按钮。"
        panel.prompt = "选择"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        let currentDirectoryTarget = CurrentDirectoryPickerTarget(panel: panel)
        panel.accessoryView = makeCurrentDirectoryAccessory(
            target: currentDirectoryTarget
        )
        panel.isAccessoryViewDisclosed = true

        let response = panel.runModal()
        let selectedURL = currentDirectoryTarget.selectedURL
            ?? (response == .OK ? panel.url : nil)
        guard let selectedURL else { return }
        do {
            completion(try FolderReference.make(from: selectedURL))
        } catch {
            presentedError = "无法保存文件夹权限：\(error.localizedDescription)"
        }
    }

    private func makeCurrentDirectoryAccessory(
        target: CurrentDirectoryPickerTarget
    ) -> NSView {
        let accessory = NSView(
            frame: NSRect(x: 0, y: 0, width: 520, height: 66)
        )
        let explanation = NSTextField(
            labelWithString:
                "需要共享或外置卷根目录时：先在上方进入该位置，再点击“使用当前打开的文件夹”。"
        )
        explanation.frame = NSRect(x: 0, y: 40, width: 520, height: 18)
        explanation.textColor = .secondaryLabelColor
        explanation.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let button = NSButton(
            title: "使用当前打开的文件夹",
            target: target,
            action: #selector(
                CurrentDirectoryPickerTarget.chooseCurrentDirectory(_:)
            )
        )
        button.bezelStyle = .rounded
        button.frame = NSRect(x: 0, y: 2, width: 190, height: 32)

        accessory.addSubview(explanation)
        accessory.addSubview(button)
        return accessory
    }

    private func chooseSourceVolume(
        completion: (FolderReference, URL, URL) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.title = "选择已挂载的 Nano"
        panel.message =
            "可以选择 Nano 卷本身；如果系统无法选中卷根目录，选择卷内任意文件夹即可，NanoIngest 会自动使用该卷的根目录。"
        panel.prompt = "配对 Nano"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return
        }

        let systemVolumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [
                .volumeNameKey,
                .volumeUUIDStringKey,
                .volumeIsInternalKey,
                .volumeIsRemovableKey
            ],
            options: []
        ) ?? []
        let candidateRoots =
            mountedVolumes.map(\.mountURL) + systemVolumes
        guard let volumeRoot = MountedVolumeResolver.root(
            containing: selectedURL,
            mountedVolumeURLs: candidateRoots
        ) else {
            presentedError =
                "无法确定所选文件夹属于哪个已挂载卷。请确认 Nano 仍已连接并处于文件传输模式。"
            return
        }

        let values = try? volumeRoot.resourceValues(forKeys: [
            .volumeIsInternalKey
        ])
        guard volumeRoot.path != "/", values?.volumeIsInternal != true else {
            presentedError =
                "请选择已挂载的 Nano 外部卷，不能把 Mac 的内部系统卷设为 Nano 来源。"
            return
        }

        do {
            let reference = try FolderReference.make(from: volumeRoot)
            completion(reference, volumeRoot, selectedURL)
        } catch {
            presentedError =
                "已找到 Nano 卷根目录 \(volumeRoot.path)，但无法保存访问权限：\(error.localizedDescription)"
        }
    }

    private func scheduleConfigurationSave() {
        pendingSave?.cancel()
        let snapshot = configuration
        let url = configurationURL
        let workItem = DispatchWorkItem {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(snapshot).write(to: url, options: .atomic)
            } catch {
                Task { @MainActor [weak self] in
                    self?.presentedError = "无法保存设置：\(error.localizedDescription)"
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
                        "macOS 通知已允许"
                    )
                } else {
                    self?.notificationAccess = .actionRequired(
                        "macOS 通知已被拒绝；可在系统设置中重新允许"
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
                notificationAccess = .granted("macOS 通知已允许")
            case .denied:
                notificationAccess = .actionRequired(
                    "macOS 通知已被拒绝；请在系统设置中重新允许"
                )
            case .notDetermined:
                notificationAccess = configuration.notificationsEnabled
                    ? .actionRequired("尚未请求通知权限；请关闭后重新开启通知开关")
                    : .notConfigured("未启用 macOS 通知")
            @unknown default:
                notificationAccess = .actionRequired("无法识别当前通知权限状态")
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

    private func sendTelegramNotification(events: [TransferEvent]) {
        let settings = configuration.telegram
        guard settings.enabled, !events.isEmpty else { return }

        let imported = events.filter { $0.status == .imported }.count
        let staged = events.filter { $0.status == .staged }.count
        let skipped = events.filter { $0.status == .skipped }.count
        let failures = events.filter { $0.status == .failed }
        let shouldSend: Bool
        if !failures.isEmpty {
            shouldSend = settings.notifyOnFailure
        } else if imported > 0 || skipped > 0 {
            shouldSend = settings.notifyOnSuccess
        } else {
            shouldSend = staged > 0 && settings.notifyOnStaged
        }
        guard shouldSend else { return }

        let firstProfile = events.first?.profileName ?? "导入规则"
        var lines = [
            failures.isEmpty ? "✅ NanoIngest 处理完成" : "⚠️ NanoIngest 处理异常",
            "规则：\(firstProfile)",
            "已导入：\(imported)　待传：\(staged)　跳过：\(skipped)　失败：\(failures.count)"
        ]
        if let failure = failures.first {
            lines.append("错误：\(failure.message)")
        }

        Task {
            do {
                try await TelegramClient.sendMessage(
                    token: settings.botToken,
                    chatID: settings.chatID,
                    text: lines.joined(separator: "\n")
                )
                await MainActor.run {
                    self.telegramStatusText = "最近一次自动通知发送成功"
                }
            } catch {
                await MainActor.run {
                    self.telegramStatusText = error.localizedDescription
                }
            }
        }
    }

    private func sendTelegramStartNotification(
        descriptor: VolumeDescriptor,
        matchingProfiles: [IngestProfile]
    ) {
        let settings = configuration.telegram
        guard settings.enabled, settings.notifyOnStart else { return }

        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        let profileNames = matchingProfiles.map(\.name).joined(separator: "、")
        let lines = [
            "📥 NanoIngest 已识别到 Nano",
            "设备：\(descriptor.volumeName)",
            "规则：\(profileNames)",
            "状态：开始读取并处理素材",
            "时间：\(formatter.string(from: Date()))"
        ]

        Task {
            do {
                try await TelegramClient.sendMessage(
                    token: settings.botToken,
                    chatID: settings.chatID,
                    text: lines.joined(separator: "\n")
                )
                await MainActor.run {
                    self.telegramStatusText = "开始处理通知发送成功"
                }
            } catch {
                await MainActor.run {
                    self.telegramStatusText = error.localizedDescription
                }
            }
        }
    }
}

@MainActor
private final class CurrentDirectoryPickerTarget: NSObject {
    private weak var panel: NSOpenPanel?
    private(set) var selectedURL: URL?

    init(panel: NSOpenPanel) {
        self.panel = panel
    }

    @objc func chooseCurrentDirectory(_ sender: Any?) {
        guard let panel, let directoryURL = panel.directoryURL else {
            NSSound.beep()
            return
        }
        selectedURL = directoryURL.standardizedFileURL
        panel.cancel(nil)
    }
}
