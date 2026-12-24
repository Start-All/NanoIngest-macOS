import SwiftUI
import NanoIngestCore

struct OverviewLibrary: View {
    @Environment(\.compactOverview) private var compact
    @Environment(\.overviewColumns) private var columns
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.interfaceMotion) private var motion

    var body: some View {
        let stacked = columns != .splitAll
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 16))
                             : AnyLayout(HStackLayout(alignment: .top, spacing: 18))
        layout {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("最近文件").font(.system(size: compact ? 18 : 21, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("查看全部") { state.show(.all) }.buttonStyle(.link)
                }
                if model.library.recent.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray").font(.system(size: 30, weight: .light))
                        Text("导入后的文件会显示在这里。").multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.library.recent.prefix(4)) { file in
                            if file.id != model.library.recent.first?.id { Divider() }
                            RecentReceipt(file: file)
                                .transition(motion.reveal)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .animation(motion.feedback, value: model.library.recent.first?.id)
            .padding(.horizontal, 20).padding(.vertical, 18)
            .frame(maxWidth: .infinity, minHeight: stacked ? 146 : 244, maxHeight: .infinity, alignment: .topLeading)
            .overviewPanel()
            QueueOverview()
                .frame(minWidth: 180, idealWidth: stacked ? nil : compact ? 220 : 280,
                       maxWidth: stacked ? .infinity : compact ? 228 : 310,
                       maxHeight: .infinity, alignment: .topLeading)
                .overviewPanel()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RecentReceipt: View {
    @Environment(\.compactOverview) private var compact
    @Environment(\.overviewColumns) private var columns
    @EnvironmentObject private var state: LibraryState
    @EnvironmentObject private var model: AppModel
    let file: ImportLedgerRecord
    var body: some View {
        Button {
            state.inspect(file)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "doc").foregroundStyle(.secondary).accessibilityHidden(true)
                Text(file.name).font(.system(size: compact ? 14 : 15)).lineLimit(1).truncationMode(.middle).help(file.name)
                Spacer(minLength: 0)
                if !compact || columns == .splitRoute {
                    Text(FileSize.text(file.sourceByteCount)).foregroundStyle(.secondary)
                        .font(.system(size: 14)).monospacedDigit().lineLimit(1).fixedSize()
                }
                ReceiptStatus(file: file)
                    .font(.system(size: compact ? 13 : 14))
                    .frame(minWidth: 80, alignment: .trailing)
                    .fixedSize()
            }
            .frame(height: compact ? 40 : 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("在访达中显示") { model.reveal(file) }
            Button("文件信息") { state.inspect(file) }
        }
    }
}

private struct QueueOverview: View {
    @Environment(\.compactOverview) private var compact
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.interfaceMotion) private var motion
    private var count: Int { model.library.queued.count }
    private var limit: Int { model.configuration.stagingLimitGB }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                state.navigate(.queue)
            } label: {
                HStack {
                    Text("待传队列").font(.system(size: compact ? 18 : 21, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.headline).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.library.queuedBytes == 0 ? "0 KB" : FileSize.text(model.library.queuedBytes))
                    .font(.system(size: compact ? 25 : 28, weight: .semibold, design: .rounded))
                    .countChange(model.library.queuedBytes)
                if limit > 0 {
                    Text("/ \(limit) GB").font(.system(size: compact ? 13 : 15)).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            .padding(.top, 10)
            if limit > 0 {
                ProgressView(value: min(1, Double(model.library.queuedBytes) / (Double(limit) * 1_000_000_000)))
                    .tint(.blue).accessibilityLabel("本地待传区")
                    .animation(motion.selection, value: model.library.queuedBytes)
            }
            if count == 0 {
                Text("队列为空。目标离线时，可以先把文件暂存在此 Mac 上。")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(FileCount.queued(count)).font(.system(size: compact ? 15 : 17, weight: .semibold)).countChange(count)
                Button("查看队列") { state.navigate(.queue) }
            }
            Spacer(minLength: 0)
        }
        .animation(motion.feedback, value: count == 0)
        .padding(.horizontal, 20).padding(.vertical, 18)
    }
}
