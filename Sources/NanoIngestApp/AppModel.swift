import AppKit
import Combine
import Foundation
import NanoIngestCore
import ServiceManagement

enum ImportActivity { case idle, scanning, importing, resuming, complete, staged, issue }

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var configuration: AppConfiguration {
        didSet {
            guard !isPreview, configurationIssue == nil, configuration != oldValue else { return }
            if oldValue.telegram != configuration.telegram {
                outbox.cancel()
                telegramStatusText = String(localized: "尚未测试")
            }
            if !installingSettings {
                settings.enqueue(configuration) { [weak self] message in
                    self?.presentedError = String(localized: "无法保存设置：\(message)")
                }
            }
            guard hasStarted else { return }
            coordinator.configure(configuration)
            if !oldValue.importOnConnect && configuration.importOnConnect { checkConnectedCameras() }
            if oldValue.profiles != configuration.profiles || oldValue.stagingFolder != configuration.stagingFolder {
                if scanFeedback != .checking { scanFeedback = nil }
                scheduleAccessCheck()
            }
            if oldValue.autoConnectSMB != configuration.autoConnectSMB
                || oldValue.bonjourServiceName != configuration.bonjourServiceName
                || oldValue.smbURL != configuration.smbURL {
                updateNetworkDiscovery()
            }
        }
    }
    @Published var configurationIssue: String?
    @Published var ledgerIssue: String?
    @Published var ledgerRecords: [ImportLedgerRecord] = [] {
        didSet { library = LedgerSummary(ledgerRecords) }
    }
    private(set) var library = LedgerSummary()
    @Published var recentEvents: [TransferEvent] = []
    @Published var mountedVolumes: [VolumeDescriptor] = []
    @Published var waitingForEject: VolumeDescriptor?
    // A later status (eject, NAS, ledger edits) can reuse .complete without
    // representing a verified transfer. Retire the receipt with its headline.
    private(set) var presentingImportResult = false
    @Published var statusText = String(localized: "等待设备") {
        didSet { presentingImportResult = false }
    }
    @Published var detailText = String(localized: "相机已就绪，可检查新素材。")
    @Published var activity: ImportActivity = .idle
    @Published private(set) var scanFeedback: ScanFeedback?
    @Published var progress: TransferProgress?
    private(set) var statistics: TransferStatistics
    // One worker may scan multiple cameras and drain the queue before going idle.
    // A later success must not hide an earlier failure in that run.
    private var runIssue: String?
    private var lastReceiptRefresh = -Double.infinity
    @Published var isWorking = false
    @Published var telegramStatusText = String(localized: "尚未测试")
    @Published var ruleAccess: [UUID: RuleAccess] = [:]
    @Published var stagingAccess = PermissionCheck.checking()
    @Published var localNetworkAccess = PermissionCheck.notConfigured(String(localized: "未启用 NAS 自动发现"))
    @Published var notificationAccess = PermissionCheck.checking()
    @Published var presentedError: String?

    private let isPreview: Bool
    let supportURL: URL
    let settings: SettingsWriter
    let database: ImportDatabase
    let access = PermissionSupport()
    let networkShares = NetworkShares()
    let outbox = TelegramOutbox()
    var hasStarted = false
    var monitoringStarted = false
    var accessTask: Task<Void, Never>?
    var notificationTask: Task<Void, Never>?
    var detection: Task<Void, Never>?
    var connectionGate = ConnectionGate()
    var telegramNotifiedMountPaths = Set<String>()
    var composer: TelegramComposer { TelegramComposer(configuration.telegram) }
    private var ledgerTask: Task<Void, Never>?
    @Published private(set) var readingLedger = false
    @Published var maintenanceTask: Task<Void, Never>?
    private var installingSettings = false

    /// The writer has already committed this configuration synchronously.
    func applySavedSettings(_ value: AppConfiguration) {
        installingSettings = true
        defer { installingSettings = false }
        configurationIssue = nil
        configuration = value
    }

    var hasPendingWork: Bool { maintenanceTask != nil || coordinator.hasPendingWork }

    func waitForPendingWork() async {
        while hasPendingWork {
            await maintenanceTask?.value
            await coordinator.waitForWork()
        }
    }

    lazy var coordinator = ImportCoordinator(database: database, configuration: configuration) { [weak self] change in
        self?.update(change)
    }
    lazy var volumeMonitor = VolumeMonitor(
        mountHandler: { [weak self] in self?.handleMount($0, manual: $1) },
        unmountHandler: { [weak self] in self?.handleUnmount($0) },
        wakeHandler: { [weak self] in self?.wake() },
        manualScanFinished: { [weak self] in self?.finishManualScan($0) }
    )
    lazy var bonjourMonitor = BonjourMonitor(
        serviceAppeared: { [weak self] in self?.bonjourServiceAppeared($0) },
        stateChanged: { [weak self] in self?.bonjourStateChanged($0) }
    )

    init(dataDirectory: URL? = nil, preview: AppConfiguration? = nil,
         statistics: TransferStatistics = TransferStatistics()) {
        self.statistics = statistics
        isPreview = preview != nil
        let override = ProcessInfo.processInfo.environment["NANOINGEST_DATA_DIR"].flatMap {
            $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true).standardizedFileURL
        }
        supportURL = dataDirectory ?? override ?? FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        )[0].appendingPathComponent("NanoIngest", isDirectory: true)
        let file = SettingsFile(url: supportURL.appendingPathComponent("configuration.json"))
        settings = SettingsWriter(file: file)
        do {
            configuration = try preview ?? file.load()
        } catch {
            configuration = AppConfiguration()
            configurationIssue = String(localized: "原设置无法读取，已暂停自动导入并保留文件。请检查数据文件夹或导入备份。")
        }
        database = ImportDatabase(baseURL: supportURL)
    }

    func start() {
        guard !isPreview, !hasStarted else { return }
        hasStarted = true
        refreshLedger()
        guard configurationIssue == nil else {
            presentedError = configurationIssue
            return
        }
        configuration.launchAtLogin = SMAppService.mainApp.status == .enabled
        startMonitoring()
    }

    func startMonitoring() {
        guard hasStarted, !monitoringStarted, configurationIssue == nil else { return }
        monitoringStarted = true
        coordinator.configure(configuration)
        volumeMonitor.start()
        volumeMonitor.scanMountedVolumes()
        suggestSMBIfNeeded()
        coordinator.resume()
        refreshPermissionStatus()
    }

    func stopMonitoring() {
        monitoringStarted = false
        coordinator.stop()
        volumeMonitor.stop()
        bonjourMonitor.stop()
        accessTask?.cancel()
        notificationTask?.cancel()
        detection?.cancel()
        ledgerTask?.cancel()
        readingLedger = false
        outbox.cancel()
        mountedVolumes = []
        scanFeedback = nil
        telegramNotifiedMountPaths.removeAll()
    }

    func applicationBecameActive() {
        guard monitoringStarted else { return }
        refreshPermissionStatus()
    }

    func scanNow() {
        guard canScan, monitoringStarted else { return }
        scanFeedback = .checking
        checkConnectedCameras(manual: true)
    }

    func finishManualScan(_ volumes: [VolumeDescriptor]?) {
        guard let volumes else { scanFeedback = .unavailable; return }
        let matched = automaticRules.contains { profile in volumes.contains(where: profile.matches) }
        scanFeedback = matched ? nil : .noMatch
    }

    func checkConnectedCameras(manual: Bool = false) {
        guard monitoringStarted, manual || configuration.importOnConnect else { return }
        coordinator.cancelCountdown()
        volumeMonitor.scanMountedVolumes(force: true, manual: manual)
        coordinator.resume(manual: false)
        refreshPermissionStatus()
    }

    func retryStagingNow() {
        guard canResume, monitoringStarted else { return }
        coordinator.resume(manual: true)
    }

    func cancelEject() { coordinator.cancelCountdown() }

    private func wake() {
        guard monitoringStarted else { return }
        coordinator.cancelCountdown()
        coordinator.resume()
        refreshPermissionStatus()
    }

    /// A repeated mount notification must never expose an intermediate
    /// disconnect. Keep access for unchanged devices while a fresh check runs.
    func refreshMountedVolume(_ volume: VolumeDescriptor) {
        let previous = mountedVolumes.first { $0.id == volume.id }
        guard previous != volume else { return }
        if previous == nil || previous?.volumeUUID != volume.volumeUUID {
            telegramNotifiedMountPaths.remove(volume.id)
            for rule in automaticRules where rule.matches(volume) {
                if let access = ruleAccess[rule.id] {
                    ruleAccess[rule.id] = RuleAccess(source: .checking(), destination: access.destination)
                }
            }
        }
        var next = mountedVolumes.filter { $0.id != volume.id }
        next.append(volume)
        mountedVolumes = next.sorted { $0.volumeName.localizedStandardCompare($1.volumeName) == .orderedAscending }
    }

    private func handleMount(_ volume: VolumeDescriptor, manual: Bool) {
        guard monitoringStarted else { return }
        refreshMountedVolume(volume)
        if scanFeedback != .checking && automaticRules.contains(where: { $0.matches(volume) }) {
            scanFeedback = nil
        }
        if volume.isNetwork { suggestSMBIfNeeded() }
        coordinator.mounted(volume, manual: manual)
        scheduleAccessCheck()
    }

    private func handleUnmount(_ url: URL) {
        let path = url.standardizedFileURL.path
        mountedVolumes.removeAll { $0.id == path }
        coordinator.unmounted(url)
        telegramNotifiedMountPaths.remove(path)
        scheduleAccessCheck()
    }

    private func update(_ change: ImportCoordinator.Change) {
        switch change {
        case .busy(let busy):
            isWorking = busy
            if !busy {
                progress = nil
                if let runIssue {
                    showImportIssue(runIssue)
                    self.runIssue = nil
                }
            }
        case .checking(let volume, let profiles):
            if let notice = composer.connected(volume, profiles: profiles),
               telegramNotifiedMountPaths.insert(volume.id).inserted { deliver(notice) }
            connectSMBIfNeeded(for: profiles)
            activity = .scanning
            statusText = String(localized: "正在检查 \(volume.volumeName)")
            detailText = String(localized: "确认是否存在需要传输的新素材")
        case .checkingQueue: connectSMBIfNeeded()
        case .started(let context, let resuming):
            statistics.begin(profileID: context.profileID, resuming: resuming)
            activity = resuming ? .resuming : .importing
            if resuming { announceResume(context) } else { deliver(composer.start(context)) }
            statusText = String(localized: "正在传输 \(context.filename)")
            detailText = context.profileName
        case .progress(let sample, let uptime):
            statistics.observe(sample, uptime: uptime)
            progress = statistics.rate.lastProgress
        case .stored(let receipt):
            statistics.stored(receipt)
            progress = nil
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastReceiptRefresh >= 1 {
                lastReceiptRefresh = now
                refreshLedger()
            }
        case .finished(let events, let resuming, let manual):
            statistics.finish(events, resuming: resuming)
            finish(events, resuming: resuming, manual: manual)
        case .countdown(let volume):
            waitingForEject = volume
        case .eject(let volume, let idle):
            ejectDevice(volume, telegramReason: idle ? String(localized: "没有需要传输的媒体")
                        : String(localized: "传输已完成"))
        }
    }

    private func finish(_ events: [TransferEvent], resuming: Bool, manual: Bool) {
        progress = nil
        refreshLedger()
        guard !events.isEmpty else {
            if resuming {
                if manual {
                    statusText = String(localized: "当前没有可补传的文件")
                    detailText = String(localized: "请检查目标是否已连接，以及对应规则是否启用")
                }
            } else {
                activity = .idle
                statusText = String(localized: "没有需要传输的媒体")
                detailText = String(localized: "没有发现需要处理的新素材")
            }
            return
        }
        recentEvents = Array((events.reversed() + recentEvents).prefix(60))
        let reports = composer
        for notice in reports.results(events, resuming: resuming) { deliver(notice) }
        if let failure = events.first(where: { $0.status == .failed || $0.sourceRemoval == .failed }) {
            if runIssue == nil { runIssue = failure.message }
            showImportIssue(failure.message)
            sendNotification(title: String(localized: "NanoIngest 需要注意"), body: detailText)
        } else if runIssue == nil {
            presentImportResult()
            sendNotification(title: String(localized: "NanoIngest 处理完成"), body: detailText)
        }
        scheduleAccessCheck()
    }

    private func showImportIssue(_ message: String) {
        activity = .issue
        statusText = String(localized: "处理完成，但有错误")
        detailText = message
    }

    func presentImportResult() {
        activity = statistics.staged > 0 ? .staged : .complete
        statusText = String(localized: "处理完成")
        detailText = statistics.completionSummary
        presentingImportResult = true
    }

    func resetStatistics() { statistics = TransferStatistics() }

    func refreshLedger() {
        ledgerTask?.cancel()
        readingLedger = true
        ledgerTask = Task {
            let records = await database.ledgerSnapshot()
            let issue = await database.readError
            guard !Task.isCancelled else { return }
            ledgerIssue = issue
            ledgerRecords = records
            readingLedger = false
        }
    }

    private func ejectDevice(
        _ descriptor: VolumeDescriptor,
        telegramReason: String
    ) {
        volumeMonitor.eject(descriptor) { [weak self] error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.presentedError = String(localized: "自动弹出失败：\(error)")
                } else if let self, self.monitoringStarted {
                    self.deliver(self.composer.ejected(descriptor, reason: telegramReason))
                    // A delayed eject may finish during another import or a queue drain.
                    guard !self.isWorking, self.activity != .issue, self.statistics.cleanupFailures == 0 else { return }
                    self.activity = .complete
                    self.statusText = String(localized: "设备已安全弹出")
                    self.detailText = descriptor.volumeName
                }
            }
        }
    }

}
