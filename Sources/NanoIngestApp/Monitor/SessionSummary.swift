import SwiftUI
import NanoIngestCore

struct SessionSummary: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.compactOverview) private var compact
    let stats: TransferStatistics

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 13) {
            SectionHeading(title: title, link: String(localized: "查看记录")) { state.show(.all) }
            SummaryBlock {
                SummaryLabel(symbol: stats.resuming ? "arrow.up" : "arrow.down", title: filedLabel, value: filedValue)
                Divider()
                SummaryLabel(symbol: "checkmark.shield", color: verificationColor,
                             title: String(localized: "完整性校验"), value: verification,
                             confirmed: stats.verified > 0)
                if stats.skipped > 0 {
                    Divider()
                    SummaryLabel(symbol: "forward.end", color: .secondary, title: String(localized: "已跳过"),
                                 value: String(localized: "\(stats.matched) / \(stats.skipped) 个内容相同"))
                }
                Divider()
                SummaryLabel(symbol: "camera", color: sourceWarning ? .orange : .secondary,
                             title: String(localized: "相机原件"), value: retention)
            }
        }
    }

    private var title: String {
        return stats.resuming ? String(localized: "本次补传") : String(localized: "本次导入")
    }

    private var filedLabel: String {
        if stats.staged > 0 && stats.imported == 0 { return String(localized: "已暂存") }
        if stats.staged > 0 { return String(localized: "已写入副本") }
        return stats.resuming ? String(localized: "已补传") : String(localized: "已导入")
    }

    private var filedValue: String {
        let amount = FileSize.text(stats.bytes)
        if stats.staged > 0 && stats.imported > 0 {
            return String(localized: "已导入 \(stats.imported) 个，已暂存 \(stats.staged) 个 · \(amount)")
        }
        return FileCount.text(stats.copies) + " · " + amount
    }

    private var verification: String {
        if stats.copies == 0 {
            if stats.skipped > 0 { return String(localized: "未写入新副本") }
            return model.currentRoute?.verification?.displayName ?? model.primaryProfile?.verificationDescription ?? "—"
        }
        return stats.verificationSummary
    }

    private var verificationColor: Color {
        stats.copies > 0 && stats.verified == stats.copies ? .green : .secondary
    }

    private var sourceWarning: Bool {
        !stats.resuming && model.currentRoute?.writingToQueue != true && model.primaryProfile?.canDeleteOriginals == true
    }

    private var retention: String {
        if stats.resuming { return String(localized: "补传不修改相机") }
        if sourceWarning { return String(localized: "直传校验通过后删除") }
        return String(localized: "保留原件")
    }
}

struct AttentionList: View {
    @Environment(\.overviewColumns) private var columns
    @Environment(\.interfaceMotion) private var motion
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.compactOverview) private var compact

    private var count: Int { model.library.queued.count }
    private var failures: Bool { model.activity == .issue || model.statistics.cleanupFailures > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 13) {
            SectionHeading(title: String(localized: "待处理"))
            SummaryBlock {
                if let issue = model.blockingIssue {
                    action("exclamationmark.triangle", String(localized: "自动导入已暂停"), issue) {
                        PreferencesButton(pane: .data, title: String(localized: "管理数据…"), symbol: "externaldrive")
                    }
                } else if failures {
                    action("exclamationmark.triangle", String(localized: "请检查最近的操作"),
                           model.statistics.cleanupFailures > 0 ? String(localized: "有原件未能按设置删除。") : model.detailText) {
                        Button("查看问题…") { state.sheet = .activity }
                    }
                } else if model.automaticRules.isEmpty {
                    action("pause.circle", String(localized: "未启用导入规则"), String(localized: "请启用一条导入规则。")) {
                        Button("导入规则…") { state.navigate(.rules) }
                    }
                }
                if count > 0 {
                    if failures || model.blockingIssue != nil || model.automaticRules.isEmpty { Divider() }
                    let amount = FileSize.text(model.library.queuedBytes)
                    action("tray", FileCount.queued(count),
                           String(localized: "已暂存在此 Mac · \(amount)")) {
                        Button { state.navigate(.queue) } label: {
                            Text("查看队列").font(columns == .single ? .body : .system(size: 15))
                                .padding(.horizontal, columns == .single ? 0 : 6)
                                .padding(.vertical, columns == .single ? 0 : 3)
                        }
                    }
                }
                if model.library.cameraRetryCount > 0 {
                    if failures || count > 0 || model.automaticRules.isEmpty || model.blockingIssue != nil { Divider() }
                    action("arrow.clockwise", FileCount.retry(model.library.cameraRetryCount),
                           String(localized: "重新连接原相机后，会替换对应的目标文件。")) {
                        Button("查看记录") { state.show(.retry) }
                    }
                }
                if !failures && model.blockingIssue == nil && !model.automaticRules.isEmpty &&
                    count == 0 && model.library.cameraRetryCount == 0 {
                    SummaryLabel(symbol: "checkmark.circle", color: .green,
                                 title: String(localized: "没有待处理项目"), value: "")
                }
            }
            .animation(motion.feedback, value: count)
        }
    }

    private func action<Actions: View>(_ icon: String, _ heading: String, _ text: String,
                                       @ViewBuilder buttons: () -> Actions) -> some View {
        HStack(spacing: compact ? 12 : 16) {
            Image(systemName: icon)
                .font(.system(size: compact ? 24 : 27, weight: .medium)).foregroundStyle(.orange).frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(heading).font(.system(size: compact ? 16 : 19, weight: .semibold))
                Text(text).font(.system(size: compact ? 14 : 16)).foregroundStyle(.secondary).lineLimit(2).help(text)
            }
            Spacer(minLength: 0)
            buttons().fixedSize().controlSize(columns == .single ? .regular : .large)
        }
        .padding(.vertical, compact ? 9 : 10)
    }
}
