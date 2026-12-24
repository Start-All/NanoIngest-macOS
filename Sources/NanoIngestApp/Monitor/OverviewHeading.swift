import SwiftUI
import NanoIngestCore

struct OverviewHeading: View {
    @Environment(\.compactOverview) private var compact
    @Environment(\.overviewColumns) private var columns
    @EnvironmentObject private var model: AppModel
    @Environment(\.interfaceMotion) private var motion
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: columns == .single ? 22 : compact ? 26 : 30, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle).help(title)
                    .accessibilityAddTraits(.isHeader)
                    .immediateTitle()
                if model.showsVerifiedCompletion {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: compact ? 23 : 27, weight: .medium))
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                        .transition(completionTransition.animation(motion.selection))
                }
                Spacer(minLength: 0)
                actions.fixedSize()
            }
            .frame(height: compact ? 32 : 37, alignment: .leading)
            Text(detail).font(.system(size: compact ? 14 : 16))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true).help(detail)
                .immediateTitle()
        }
        // Reserve the two-line explanation and bottom gap even when a
        // short connection message replaces a long scan or permission hint.
        .frame(height: compact ? 83 : 94, alignment: .topLeading)
    }

    private var completionTransition: AnyTransition {
        if motion.reduced { return .identity }
        if #available(macOS 26.0, *) {
            return .asymmetric(insertion: AnyTransition(.symbolEffect(.drawOn)), removal: .opacity)
        }
        return .asymmetric(insertion: AnyTransition(.symbolEffect(.appear)), removal: .opacity)
    }

    @ViewBuilder private var actions: some View {
        if model.waitingForEject != nil {
            Button("取消弹出", action: model.cancelEject).controlSize(.large)
        } else if model.blockingIssue != nil {
            PreferencesButton(pane: .data, title: String(localized: "管理数据…"), symbol: "externaldrive")
        } else if model.isWorking || model.scanFeedback == .checking {
            ProgressView().controlSize(.small)
        } else if model.activity == .issue || model.statistics.cleanupFailures > 0 {
            Button("查看问题…") { state.sheet = .activity }
        } else if model.scanFeedback != nil {
            Button("帮助与权限") { state.sheet = .access }
        } else if model.needsPairing {
            if columns == .single {
                Button("如何连接相机？", systemImage: "questionmark.circle") { state.sheet = .access }
                    .labelStyle(.iconOnly).imageScale(.large).buttonStyle(.link)
                    .help("如何连接相机？")
            } else {
                Button("如何连接相机？") { state.sheet = .access }.buttonStyle(.link)
            }
        } else if model.queueNeedsRule {
            Button("导入规则…") { state.navigate(.rules) }
        } else if model.automaticRules.isEmpty {
            Button("设置自动导入") { state.navigate(.rules) }
        } else if !model.library.queued.isEmpty {
            Button(model.pendingAction, action: model.retryStagingNow).disabled(!model.canResume)
        } else if let date = model.statistics.finishedAt {
            Text(date, format: .dateTime.month(.abbreviated).day().hour().minute()).font(.system(size: 14)).foregroundStyle(.secondary)
        }
    }

    private var title: String {
        if model.blockingIssue != nil { return String(localized: "自动导入已暂停") }
        if model.needsPairing { return String(localized: "准备首次导入") }
        if let camera = model.waitingForEject { return String(localized: "即将弹出 \(camera.volumeName)") }
        if model.isWorking { return model.statusText }
        if model.activity == .issue || model.statistics.cleanupFailures > 0 { return String(localized: "需要处理") }
        if let feedback = model.scanFeedback { return feedback.title }
        if model.queueNeedsRule { return String(localized: "待传规则已停用") }
        if !model.configuration.importOnConnect || model.automaticRules.isEmpty {
            return String(localized: "自动导入已暂停")
        }
        if !model.library.queued.isEmpty { return String(localized: "等待补传") }
        if model.activity == .complete { return model.statusText }
        if let profile = model.primaryProfile, model.attached(to: profile) != nil {
            return String(localized: "相机已连接")
        }
        return String(localized: "等待相机连接")
    }

    private var detail: String {
        if let issue = model.blockingIssue { return issue }
        if model.waitingForEject != nil { return String(localized: "未发现新素材，将在检查结束 10 秒后弹出。") }
        if model.isWorking || model.activity == .issue { return model.detailText }
        if model.statistics.cleanupFailures > 0 { return String(localized: "有原件未能按设置删除。") }

        if let feedback = model.scanFeedback { return feedback.detail }
        if model.needsPairing {
            return model.configuration.importOnConnect
                ? String(localized: "选择相机和目标文件夹，接入设备后会自动导入新视频。")
                : String(localized: "选择两个文件夹后，点按“立即检查”手动导入。")
        }
        if model.queueNeedsRule { return String(localized: "请启用待传文件对应的导入规则。") }
        if model.automaticRules.isEmpty { return String(localized: "请启用一条导入规则。") }
        if !model.configuration.importOnConnect {
            return String(localized: "可随时点按“立即检查”手动导入。已暂存的文件仍会自动补传。")
        }
        if !model.library.queued.isEmpty {
            return String(localized: "副本仍在此 Mac 上。目标可用后自动补传，无需连接相机。")
        }
        if model.activity == .complete { return model.detailText }
        if let profile = model.primaryProfile, model.attached(to: profile) != nil { return model.detailText }
        return String(localized: "自动导入已开启。在相机上选择文件传输即可开始。")
    }
}
