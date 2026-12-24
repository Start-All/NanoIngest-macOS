import SwiftUI
import NanoIngestCore

struct QueueHeading: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.interfaceMotion) private var motion

    private var transfer: TransferProgress? {
        guard let sample = model.currentRoute, model.activity == .resuming || sample.writingToQueue else { return nil }
        return sample
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 16) {
                Image(systemName: model.library.queued.isEmpty ? "tray.fill" : "tray.full.fill")
                    .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                    .animation(motion.feedback, value: model.library.queued.isEmpty)
                    .font(.system(size: 31)).symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    QueueUsage()
                    Text(model.library.queued.isEmpty ? String(localized: "没有等待补传的文件")
                         : String(localized: "目标可用后会自动补传，无需重新连接相机。"))
                        .font(.system(size: 14)).foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    HStack { buttons }
                    VStack(alignment: .trailing, spacing: 8) { buttons }
                }
            }
            if let transfer {
                TransferLine(progress: transfer, stream: model.statistics.rate.stream,
                             recording: model.progress == nil, resuming: model.activity == .resuming)
                    .transition(motion.reveal)
            }
        }
        .lineLimit(2)
        .padding(20)
        .animation(motion.selection, value: transfer != nil)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder private var buttons: some View {
        Button("打开待传区") { model.reveal(model.configuration.stagingFolder) }
        Button("立即补传", action: model.retryStagingNow)
            .buttonStyle(.borderedProminent)
            .disabled(!model.canResume)
    }
}

struct QueueUsage: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let used = FileSize.text(model.library.queuedBytes)
        let limit = model.configuration.stagingLimitGB
        HStack {
            Text("本地待传区").font(.system(size: 17, weight: .semibold))
            Text(limit > 0 ? "\(used) / \(limit) GB" : used)
                .foregroundStyle(.secondary).countChange(model.library.queuedBytes)
        }.lineLimit(1)
    }
}
