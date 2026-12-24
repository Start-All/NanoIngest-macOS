import SwiftUI
import NanoIngestCore

struct QueueHeading: View {
    @Environment(\.interfaceStyle) private var style
    @EnvironmentObject private var model: AppModel
    @Environment(\.interfaceMotion) private var motion

    @State private var compact = false

    private var transfer: TransferProgress? {
        guard let sample = model.currentRoute, model.activity == .resuming || sample.writingToQueue else { return nil }
        return sample
    }

    private var detail: String {
        if model.library.queued.isEmpty { return String(localized: "没有等待补传的文件") }
        if model.queueNeedsRule { return String(localized: "请启用待传文件对应的导入规则。") }
        if model.enabledQueueCount < model.library.queued.count {
            return String(localized: "部分规则已停用。只有启用的规则会自动补传。")
        }
        return String(localized: "目标可用后会自动补传，无需重新连接相机。")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if compact {
                VStack(alignment: .leading, spacing: 12) {
                    summary
                    ViewThatFits(in: .horizontal) {
                        HStack { buttons }
                        VStack(alignment: .leading, spacing: 8) { buttons }
                    }
                }
            } else {
                HStack(spacing: 16) {
                    summary
                    Spacer(minLength: 0)
                    HStack { buttons }.fixedSize()
                }
            }
            if let transfer {
                TransferLine(progress: transfer, stream: model.statistics.rate.stream,
                             recorded: model.progress == nil, resuming: model.activity == .resuming)
                    .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, compact ? 16 : 20)
        .padding(.vertical, compact ? 12 : 20)
        .onGeometryChange(for: Bool.self) { $0.size.width < 660 } action: { compact = $0 }
        .overlay(alignment: .bottom) { Divider() }
    }

    private var summary: some View {
        HStack(spacing: 14) {
            Image(systemName: model.library.queued.isEmpty ? "tray.fill" : "tray.full.fill")
                .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                .animation(motion.feedback, value: model.library.queued.isEmpty)
                .font(style == .classic ? .system(size: 31) : .largeTitle).symbolRenderingMode(.hierarchical)
                .frame(width: 40, height: 40)
                .foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                QueueUsage()
                if transfer == nil {
                    Text(detail)
                        .font(style == .classic && !compact ? .system(size: 14) : .body)
                        .foregroundStyle(.secondary).lineLimit(4)
                }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        Button("打开待传区") { model.reveal(model.configuration.stagingFolder) }
        Button("立即补传", action: model.retryStagingNow)
            .primaryImportAction(style)
            .disabled(!model.canResume)
    }
}

struct QueueAmount: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let used = FileSize.text(model.library.queuedBytes)
        let limit = model.configuration.stagingLimitGB
        Text(limit > 0 ? "\(used) / \(limit) GB" : used)
            .countChange(model.library.queuedBytes)
    }
}

struct QueueUsage: View {
    @Environment(\.interfaceStyle) private var style
    var body: some View {
        let title = Text("本地待传区").font((style == .classic ? Font.title2 : .title3).weight(.semibold))
        let amount = QueueAmount().font(.body).foregroundStyle(.secondary)
        ViewThatFits(in: .horizontal) {
            HStack { title; amount }
            VStack(alignment: .leading, spacing: 4) { title; amount }
        }
    }
}
