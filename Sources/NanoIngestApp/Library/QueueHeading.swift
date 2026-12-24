import SwiftUI
import NanoIngestCore

struct QueueHeading: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 16) {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 31)).symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    QueueUsage()
                    Text(model.library.queued.isEmpty ? String(localized: "没有等待补传的文件")
                         : String(localized: "目标可用后会自动补传，无需重新连接相机。"))
                        .font(.callout).foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    HStack { buttons }
                    VStack(alignment: .trailing, spacing: 8) { buttons }
                }
            }
            if let progress = model.progress, model.activity == .resuming || progress.writingToQueue {
                TransferLine(progress: progress, resuming: model.activity == .resuming)
            }
        }
        .lineLimit(2)
        .padding(20)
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
            Text("本地待传区").font(.headline)
            Text(limit > 0 ? "\(used) / \(limit) GB" : used)
                .foregroundStyle(.secondary).monospacedDigit()
        }.lineLimit(1)
    }
}
