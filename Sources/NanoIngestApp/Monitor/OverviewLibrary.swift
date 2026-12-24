import SwiftUI
import NanoIngestCore

struct OverviewLibrary: View {
    @Environment(\.overviewColumns) private var columns
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.interfaceMotion) private var motion

    var body: some View {
        let stacked = columns != .splitAll
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 16))
                             : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: String(localized: "最近文件"), link: String(localized: "查看全部")) {
                    state.show(.all)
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
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: stacked ? 146 : 212, maxHeight: .infinity, alignment: .topLeading)
            .overviewPanel()
            QueueOverview()
                .frame(minWidth: 180, idealWidth: stacked ? nil : 250,
                       maxWidth: stacked ? .infinity : 280,
                       maxHeight: .infinity, alignment: .topLeading)
                .overviewPanel()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RecentReceipt: View {
    @EnvironmentObject private var state: LibraryState
    @EnvironmentObject private var model: AppModel
    let file: ImportLedgerRecord
    var body: some View {
        Button {
            state.inspect(file)
        } label: {
            GeometryReader { row in
                HStack(spacing: 8) {
                    Image(systemName: "doc").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(file.name).lineLimit(1).truncationMode(.middle).help(file.name)
                    Spacer(minLength: 0)
                    if row.size.width >= 400 {
                        Text(FileSize.text(file.sourceByteCount)).foregroundStyle(.secondary)
                            .monospacedDigit().fixedSize()
                    }
                    ReceiptStatus(file: file)
                        .frame(minWidth: 88, alignment: .trailing)
                        .fixedSize()
                }
                .font(.workspaceBody)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .frame(height: 36)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("在访达中显示") { model.reveal(file) }
            Button("文件信息") { state.inspect(file) }
        }
    }
}

private struct QueueOverview: View {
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
                    Text("待传队列").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.headline).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(FileSize.text(model.library.queuedBytes))
                    .font(.title.weight(.semibold))
                    .countChange(model.library.queuedBytes)
                if limit > 0 {
                    Text("/ \(limit) GB").font(.body).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            .padding(.top, 4)
            if limit > 0 {
                ProgressView(value: min(1, Double(model.library.queuedBytes) / (Double(limit) * 1_000_000_000)))
                    .accessibilityLabel("本地待传区")
                    .animation(motion.selection, value: model.library.queuedBytes)
            }
            if count == 0 {
                Text("队列为空。目标离线时，可以先把文件暂存在此 Mac 上。")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(FileCount.queued(count)).font(.workspaceBody.weight(.medium)).countChange(count)
                Button("查看队列") { state.navigate(.queue) }
            }
            Spacer(minLength: 0)
        }
        .animation(motion.feedback, value: count == 0)
        .padding(16)
    }
}
