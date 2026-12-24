import SwiftUI
import NanoIngestCore

struct SessionSummary: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.compactOverview) private var compact
    private var stats: TransferStatistics { model.statistics }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 15) {
            SectionHeading(title: title, link: String(localized: "查看记录")) { state.show(.all) }
            SummaryBlock {
                if stats.startedAt != nil {
                    SummaryLabel(symbol: stats.resuming ? "arrow.up" : "arrow.down", title: filedLabel, value: filedValue)
                    Divider()
                    SummaryLabel(symbol: "checkmark.shield", color: verificationColor,
                                 title: String(localized: "完整性校验"), value: verification)
                    if stats.skipped > 0 {
                        Divider()
                        SummaryLabel(symbol: "forward.end", color: .secondary, title: String(localized: "已跳过"),
                                     value: String(localized: "\(stats.skipped) 个文件，\(stats.matched) 个内容相同"))
                    }
                } else if let rule = model.primaryProfile {
                    SummaryLabel(symbol: "folder", title: String(localized: "文件夹规则"), value: folderExample(rule))
                    Divider()
                    SummaryLabel(symbol: "checkmark.shield", color: rule.verification == .sha256 ? .green : .secondary,
                                 title: String(localized: "完整性校验"), value: rule.verification.displayName)
                }
                Divider()
                SummaryLabel(symbol: "camera", color: sourceWarning ? .orange : .secondary,
                             title: String(localized: "相机原件"), value: retention)
            }
        }
    }

    private var title: String {
        if stats.startedAt == nil { return String(localized: "导入方式") }
        if stats.finishedAt != nil { return String(localized: "上次处理") }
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
        return String(localized: "\(stats.copies) 个文件 · \(amount)")
    }

    private var verification: String {
        if stats.copies == 0 {
            if stats.skipped > 0 { return String(localized: "未写入新副本") }
            return model.primaryProfile?.verification.displayName ?? "—"
        }
        return String(localized: "\(stats.verified) / \(stats.copies) 已通过 SHA-256")
    }

    private var verificationColor: Color {
        if stats.copies == 0 { return .secondary }
        return stats.verified == stats.copies ? .green : .orange
    }
    private var sourceWarning: Bool {
        stats.removedOriginals > 0 || stats.cleanupFailures > 0 ||
            model.primaryProfile?.deleteSourceAfterVerifiedImport == true
    }

    private var retention: String {
        if stats.resuming { return String(localized: "补传不修改相机") }
        if stats.removedOriginals > 0 { return String(localized: "已按规则删除 \(stats.removedOriginals) 个原件") }
        if stats.finishedAt != nil { return String(localized: "已保留原件") }
        if model.primaryProfile?.deleteSourceAfterVerifiedImport == true {
            return String(localized: "直传校验通过后删除")
        }
        return String(localized: "保留原件")
    }

    private func folderExample(_ rule: IngestProfile) -> String {
        TemplateRenderer.previewPath(folderTemplate: rule.folderTemplate, filenameTemplate: rule.filenameTemplate,
                                     date: Date(), sourceFilename: "DJI_0001.MP4", timeZoneIdentifier: rule.timeZoneIdentifier)
    }
}

struct AttentionList: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.compactOverview) private var compact

    private var count: Int { model.library.queued.count }
    private var failures: Bool { model.activity == .issue || model.statistics.cleanupFailures > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 15) {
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
                    action("tray", String(localized: "\(count) 个文件待补传"),
                           String(localized: "已暂存在此 Mac · \(amount)")) {
                        Button("查看队列") { state.navigate(.queue) }
                    }
                }
                if model.library.retryCount > 0 {
                    if failures || count > 0 || model.automaticRules.isEmpty || model.blockingIssue != nil { Divider() }
                    action("arrow.clockwise", String(localized: "\(model.library.retryCount) 个文件等待重传"),
                           String(localized: "重新连接原相机后，会替换对应的目标文件。")) {
                        Button("查看记录") { state.show(.retry) }
                    }
                }
                if !failures && model.blockingIssue == nil && !model.automaticRules.isEmpty &&
                    count == 0 && model.library.retryCount == 0 {
                    SummaryLabel(symbol: "checkmark.circle", color: .green,
                                 title: String(localized: "没有待处理项目"), value: "")
                }
            }
        }
    }

    private func action<Actions: View>(_ icon: String, _ heading: String, _ text: String,
                                       @ViewBuilder buttons: () -> Actions) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium)).foregroundStyle(.orange).frame(width: 29)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(heading).font(.system(size: 16, weight: .semibold))
                Text(text).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(2).help(text)
            }
            Spacer()
            buttons().fixedSize().controlSize(.large)
        }
        .padding(.vertical, compact ? 10 : 14)
    }
}
