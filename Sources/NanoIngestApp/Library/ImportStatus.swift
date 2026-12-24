import Foundation
import NanoIngestCore

extension IngestProfile {
    var isPaired: Bool { source.authorizationFolder.isConfigured && destination.isConfigured }
    var canDeleteOriginals: Bool { deleteSourceAfterVerifiedImport && transferMode != .alwaysStage }

    var verificationDescription: String {
        if canDeleteOriginals && verification != .sha256 {
            if transferMode == .directWithStaging {
                return String(localized: "直传强制 SHA-256，暂存按规则校验")
            }
            return VerificationMode.sha256.displayName
        }
        return verification.displayName
    }

    var displayName: String {
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty ? String(localized: "未命名规则") : label
    }
}

enum ScanFeedback {
    case checking, noMatch, unavailable
    var title: String {
        switch self {
        case .checking: return String(localized: "正在检查已连接的设备")
        case .noMatch: return String(localized: "没有找到匹配的相机")
        case .unavailable: return String(localized: "无法读取设备列表")
        }
    }
    var detail: String {
        switch self {
        case .checking: return String(localized: "正在核对已启用的导入规则。")
        case .noMatch: return String(localized: "请确认相机已进入文件传输模式，并检查导入规则中的设备匹配条件。")
        case .unavailable: return String(localized: "请先在访达中确认设备已挂载，然后重试。")
        }
    }
}

extension AppModel {
    /// A mount, an empty scan or an eject countdown alone is not a transfer.
    /// Keep this page stable between files in the same pass.
    var showsTransfer: Bool {
        isWorking && (activity == .importing || activity == .resuming)
            && statistics.rate.lastProgress != nil && statistics.finishedAt == nil
    }

    var currentRoute: TransferProgress? { progress ?? (showsTransfer ? statistics.rate.lastProgress : nil) }

    /// A checkmark represents successful read-back, never just an empty queue,
    /// a completed write, or a system eject callback.
    var showsVerifiedCompletion: Bool {
        presentingImportResult && activity == .complete && !isWorking && statistics.finishedAt != nil
            && statistics.imported > 0 && statistics.verified == statistics.imported
            && statistics.staged == 0 && statistics.skipped == statistics.matched
            && statistics.failures == 0 && statistics.cleanupFailures == 0
            && blockingIssue == nil && scanFeedback == nil && waitingForEject == nil
            && configuration.importOnConnect && !automaticRules.isEmpty && library.queued.isEmpty
    }

    var blockingIssue: String? { configurationIssue ?? ledgerIssue }
    var automaticRules: [IngestProfile] { configuration.profiles.filter { $0.enabled && $0.isPaired } }
    var canToggleAutomaticImport: Bool { maintenanceTask == nil && blockingIssue == nil }
    var canScan: Bool {
        canChangeFolders && scanFeedback != .checking && !automaticRules.isEmpty
    }
    var enabledQueueCount: Int {
        configuration.profiles.reduce(0) { sum, profile in
            guard profile.enabled, profile.destination.isConfigured else { return sum }
            return sum + (library.queuedByRule[profile.id] ?? 0)
        }
    }
    var canResume: Bool { canChangeFolders && enabledQueueCount > 0 }
    var queueNeedsRule: Bool { !library.queued.isEmpty && enabledQueueCount == 0 }
    var allQueueDestinationsOffline: Bool {
        !library.queuedByRule.isEmpty && library.queuedByRule.keys.allSatisfy { ruleAccess[$0]?.destination.state == .unavailable }
    }
    var needsPairing: Bool {
        blockingIssue == nil && !configuration.profiles.contains(where: \.isPaired) && ledgerRecords.isEmpty
    }
    var primaryProfile: IngestProfile? {
        if let id = currentRoute?.profileID, let current = configuration.profiles.first(where: { $0.id == id }) {
            return current
        }
        if isWorking, activity == .importing || activity == .resuming, let id = statistics.profileID, let current = configuration.profiles.first(where: { $0.id == id }) {
            return current
        }
        let available = automaticRules
        return available.first { rule in mountedVolumes.contains(where: rule.matches) } ?? available.first
            ?? configuration.profiles.first(where: \.enabled) ?? configuration.profiles.first
    }
    var attachedCameraDetail: String? {
        guard let profile = primaryProfile, attached(to: profile) != nil else { return nil }
        let access = ruleAccess[profile.id]?.source ?? .checking()
        return access.state == .granted ? detailText : access.detail
    }
    var pendingAction: String {
        let count = enabledQueueCount
        let suffix = count == 0 ? "" : String(localized: "（\(count)）")
        return String(localized: "立即补传\(suffix)")
    }
    var menuStatus: String {
        if blockingIssue != nil { return String(localized: "自动导入已暂停") }
        if let progress { return progress.headline(resuming: activity == .resuming) }
        if showsTransfer { return String(localized: "已写入账本") }
        if waitingForEject != nil { return String(localized: "即将弹出相机") }
        if isWorking { return statusText }
        if activity == .issue { return String(localized: "部分文件未能导入") }
        if let scanFeedback { return scanFeedback.title }
        if needsPairing { return String(localized: "设置自动导入") }
        if queueNeedsRule { return String(localized: "待传规则已停用") }
        if !configuration.importOnConnect { return String(localized: "自动导入已暂停") }
        if automaticRules.isEmpty { return String(localized: "未启用导入规则") }
        if !library.queued.isEmpty {
            return String(localized: "\(library.queued.count) 个文件等待补传")
        }
        return statusText
    }
    var statusSymbol: String {
        if isWorking { return "arrow.triangle.2.circlepath" }
        if blockingIssue != nil || activity == .issue { return "exclamationmark.triangle" }
        if !library.queued.isEmpty { return "tray.full" }
        return "externaldrive.badge.icloud"
    }
}

extension TransferProgress {
    var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(readBackBytes ?? completedBytes) / Double(totalBytes)))
    }

    func headline(resuming: Bool) -> String {
        if let readBackBytes {
            if readBackBytes >= totalBytes { return String(localized: "正在完成写入") }
            return writingToQueue ? String(localized: "正在校验本地副本") : String(localized: "正在校验目标副本")
        }
        if writingToQueue { return String(localized: "正在暂存") }
        return resuming ? String(localized: "正在补传") : String(localized: "正在导入")
    }
}

extension ImportLedgerRecord {
    var name: String { (destinationRelativePath as NSString).lastPathComponent }
    var locationName: String {
        if status == .staged { return String(localized: "此 Mac") }
        return (destinationIdentity as NSString).lastPathComponent
    }
    var statusName: String {
        if status == .staged && retryRequestedAt != nil { return String(localized: "待传并替换") }
        if retryRequestedAt != nil { return String(localized: "等待重传") }
        if copyCheck == .identical { return String(localized: "内容相同") }
        switch status {
        case .imported: return String(localized: "已导入")
        case .skipped: return String(localized: "已跳过")
        case .staged: return String(localized: "待补传")
        case .failed: return String(localized: "失败")
        }
    }
    var checkDescription: String {
        switch copyCheck {
        case .sha256: return String(localized: "SHA-256 校验通过")
        case .size: return String(localized: "大小一致")
        case .identical: return String(localized: "已有文件的 SHA-256 相同")
        case .unchecked: return String(localized: "未回读副本")
        case .nameOnly: return String(localized: "按名称跳过，未确认内容相同")
        case nil: return String(localized: "未记录")
        }
    }
}

enum FileSize {
    static func text(_ value: Int64) -> String {
        value > 0 ? ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
            : String(localized: "0 字节")
    }
}

/// English and Simplified Chinese have different singular forms. Keep the
/// home page, live summary and ledger footer consistent when one file remains.
enum FileCount {
    static func text(_ count: Int) -> String {
        count == 1 ? String(localized: "1 个文件") : String(localized: "\(count) 个文件")
    }

    static func queued(_ count: Int) -> String {
        count == 1 ? String(localized: "1 个文件待补传") : String(localized: "\(count) 个文件待补传")
    }

    static func retry(_ count: Int) -> String {
        count == 1 ? String(localized: "1 个文件等待重传") : String(localized: "\(count) 个文件等待重传")
    }
}
