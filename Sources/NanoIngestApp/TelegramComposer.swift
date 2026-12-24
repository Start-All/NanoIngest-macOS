import Foundation
import NanoIngestCore

struct TelegramNotice: Equatable, Sendable {
    let text: String
    let confirmation: String
    var isTest = false
}

/// Compose messages without opening files, resolving bookmarks or making requests.
struct TelegramComposer {
    let settings: TelegramSettings
    let timestamp: String

    init(_ settings: TelegramSettings, now: Date = Date()) {
        self.settings = settings
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = String(localized: "yyyy年M月d日 HH:mm")
        timestamp = String(localized: "时间：\(formatter.string(from: now))")
    }

    func test() -> TelegramNotice {
        TelegramNotice(text: String(localized: "✅ NanoIngest Telegram 通知测试成功") + "\n" + timestamp,
                       confirmation: String(localized: "测试消息发送成功"), isTest: true)
    }

    func connected(_ volume: VolumeDescriptor, profiles: [IngestProfile]) -> TelegramNotice? {
        guard settings.enabled, settings.notifyOnDeviceConnected, !profiles.isEmpty else { return nil }
        let rules = summary(profiles.map(\.name), fallback: String(localized: "导入规则"))
        return notice([String(localized: "🔌 NanoIngest 设备已连接"),
                       String(localized: "设备：\(field(volume.volumeName))"),
                       String(localized: "匹配规则：\(rules)")],
                      String(localized: "设备连接通知发送成功"))
    }

    func ejected(_ volume: VolumeDescriptor, reason: String) -> TelegramNotice? {
        guard settings.enabled, settings.notifyOnSafeEject else { return nil }
        return notice([String(localized: "⏏️ NanoIngest 设备已安全弹出"),
                       String(localized: "设备：\(field(volume.volumeName))"),
                       String(localized: "原因：\(field(reason))")],
                      String(localized: "设备安全弹出通知发送成功"))
    }

    func start(_ context: TransferStartContext) -> TelegramNotice? {
        guard settings.enabled, settings.notifyOnStart else { return nil }
        let task = context.isRequestedRetry ? String(localized: "重新传输账本中指定的素材") : String(localized: "导入新素材")
        return notice([String(localized: "📥 NanoIngest 开始传输"), devices([context.sourceDeviceName]),
                       String(localized: "规则：\(field(context.profileName))"),
                       String(localized: "任务：\(task)")], String(localized: "开始传输通知发送成功"))
    }

    func resume(_ context: TransferStartContext, profiles: [IngestProfile],
                ledger: [ImportLedgerRecord]) -> TelegramNotice? {
        guard settings.enabled, settings.notifyOnStagingFlush else { return nil }
        let enabled = profiles.filter(\.enabled)
        let ids = Set(enabled.map(\.id))
        let rows = ledger.filter { $0.status == .staged && ids.contains($0.profileID) }
        let active = Set(rows.map(\.profileID)).union([context.profileID])
        let folders = enabled.filter { active.contains($0.id) }.map {
            ($0.destination.displayPath as NSString).lastPathComponent
        }
        let targets = summary(folders, fallback: String(localized: "已配置的 NAS 目标"))
        return notice([String(localized: "🔄 NanoIngest 开始补传"),
                       devices(rows.map(\.sourceDeviceName) + [context.sourceDeviceName]),
                       String(localized: "待传文件：\(max(context.pendingFileCount, 1))"),
                       String(localized: "目标：\(targets)")], String(localized: "开始补传通知发送成功"))
    }

    func results(_ events: [TransferEvent], resuming: Bool) -> [TelegramNotice] {
        guard settings.enabled, !events.isEmpty else { return [] }
        let groups = Dictionary(grouping: events, by: \.status)
        let uploaded = groups[.imported] ?? []
        let skipped = groups[.skipped]?.count ?? 0
        let staged = groups[.staged] ?? []
        // An imported copy can still carry a failure to remove its original.
        // Keep the copy count accurate and report the cleanup error separately.
        let failed = events.filter { $0.status == .failed || $0.sourceRemoval == .failed }
        let device = devices(events.map(\.sourceDeviceName))
        let profiles = summary(events.map(\.profileName), fallback: String(localized: "导入规则"))
        let rules = String(localized: "规则：\(profiles)")
        let skipLine = String(localized: "已跳过：\(skipped)")
        let sentLine = String(localized: "已上传：\(uploaded.count)")
        let failureLine = String(localized: "失败：\(failed.count)")
        let labels = datesOfUploads(uploaded)
        let dates = labels.isEmpty ? [] : [String(localized: "媒体日期：")] + breakdown(labels)
        if resuming {
            guard settings.notifyOnStagingFlush else { return [] }
            let title = failed.isEmpty ? String(localized: "✅ NanoIngest 补传完成") : String(localized: "⚠️ NanoIngest 补传异常")
            var lines = [title, device, ""] + dates + ["", String(localized: "已补传：\(uploaded.count)"), skipLine]
            if !failed.isEmpty { lines += [failureLine, "", String(localized: "错误明细：")] }
            return [notice(lines, String(localized: "补传结果通知发送成功"), errors: failed)]
        }
        var notices = [TelegramNotice]()
        if settings.notifyOnSuccess && (uploaded.contains { $0.sourceRemoval != .failed } || skipped > 0) {
            notices.append(notice([String(localized: "✅ NanoIngest 传输完成"), device, rules, ""]
                + dates + ["", sentLine, skipLine], String(localized: "传输完成通知发送成功")))
        }
        if settings.notifyOnStaged, !staged.isEmpty {
            let reasons = Dictionary(grouping: staged) { field($0.message) }
            let details = reasons.keys.sorted().map { String(localized: "\($0)：\(reasons[$0]?.count ?? 0)") }
            notices.append(notice([String(localized: "📦 NanoIngest 素材已进入待传区"),
                                   devices(staged.map(\.sourceDeviceName)), rules, "", String(localized: "原因：")]
                + breakdown(details) + ["", String(localized: "本次新增待传：\(staged.count)")],
                                  String(localized: "待传区通知发送成功")))
        }
        if settings.notifyOnFailure, !failed.isEmpty {
            notices.append(notice([String(localized: "⚠️ NanoIngest 处理异常"), device, rules, "",
                                   sentLine, String(localized: "待传：\(staged.count)"), failureLine,
                                   "", String(localized: "错误明细：")],
                                  String(localized: "处理异常通知发送成功"), errors: failed))
        }
        return notices
    }

    /// Reserve space for device and rule names, totals, errors and the timestamp.
    private func breakdown(_ lines: [String]) -> [String] {
        var remaining = 2_200
        for (index, line) in lines.enumerated() {
            remaining -= line.utf16.count + 1
            if remaining < 0 { return Array(lines.prefix(index)) + ["…"] }
        }
        return lines
    }

    private func datesOfUploads(_ events: [TransferEvent]) -> [String] {
        var counts: [Int: (label: String, count: Int)] = [:]
        let calendar = Calendar(identifier: .gregorian)
        for event in events {
            guard let date = event.mediaDate else { continue }
            let zone = TimeZone(identifier: event.mediaTimeZoneIdentifier) ?? .current
            let parts = calendar.dateComponents(in: zone, from: date)
            guard let year = parts.year, let month = parts.month, let day = parts.day else { continue }
            let key = year * 10_000 + month * 100 + day
            let label = String(localized: "\(String(year))年\(month)月\(day)日")
            counts[key, default: (label, 0)].count += 1
        }
        if events.isEmpty { return [String(localized: "无新上传")] }
        return counts.sorted { $0.key < $1.key }.map {
            String(localized: "\($0.value.label)：\($0.value.count)")
        }
    }

    private func notice(_ lines: [String], _ confirmation: String, errors: [TransferEvent] = []) -> TelegramNotice {
        var text = lines.joined(separator: "\n").telegramPrefix(3_350)
        for (index, event) in errors.enumerated() {
            let name = (event.sourcePath as NSString).lastPathComponent
            let rule = field(event.profileName)
            let subject = event.byteCount > 0 && !name.isEmpty ? field(name) : String(localized: "规则“\(rule)”")
            let detail = String(localized: "\(index + 1). \(subject)：\(field(event.message))")
            if text.utf16.count + detail.utf16.count > 3_740 {
                text += "\n" + String(localized: "另有 \(errors.count - index) 条错误因消息长度限制未列出")
                break
            }
            text += "\n" + detail
        }
        return TelegramNotice(text: text + "\n" + timestamp, confirmation: confirmation)
    }

    private func devices(_ values: [String]) -> String {
        let list = summary(values, fallback: String(localized: "未知设备"))
        return String(localized: "设备：\(list)")
    }

    private func summary(_ values: [String], fallback: String) -> String {
        // A large import often consists of thousands of files from one device.
        var raw = Set<String>()
        var seen = Set<String>()
        let unique = values.filter { raw.insert($0).inserted }.map(field)
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        return unique.isEmpty ? fallback : unique.joined(separator: String(localized: "、")).telegramPrefix(240)
    }

    private func field(_ input: String) -> String {
        var value = input.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for raw in [settings.botToken, settings.chatID] {
            let secret = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !secret.isEmpty else { continue }
            value = value.replacingOccurrences(of: secret, with: "•••")
        }
        // Framework error strings may contain a complete local path or server URL.
        value = value.replacingOccurrences(of: #"(?i)(?:(?:smb|https?|file)://|/).*"#,
                                            with: "…", options: .regularExpression)
        return value.utf16.count <= 350 ? value : value.telegramPrefix(349) + "…"
    }
}
