import SwiftUI
import NanoIngestCore

struct ActivityLog: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @State private var issuesOnly = false
    @State private var search = ""
    private var events: [TransferEvent] {
        model.recentEvents.filter { event in
            if issuesOnly, event.status != .failed && event.sourceRemoval != .failed { return false }
            return search.isEmpty || [event.profileName, event.sourcePath, event.destinationPath, event.message]
                .contains { $0.localizedStandardContains(search) }
        }
    }

    var body: some View {
        List(events) { event in
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: status(event).0)
                    .foregroundStyle(status(event).1)
                    .font(.title3)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 5) {
                    Text(event.profileName + " · " + (event.sourcePath as NSString).lastPathComponent)
                        .font(.headline).lineLimit(1).truncationMode(.middle)
                    Text(event.message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text(event.destinationPath).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.middle).help(event.destinationPath)
                }
                .textSelection(.enabled)
                Spacer()
                Text(event.timestamp, format: .dateTime.hour().minute().second())
                    .font(.callout).monospacedDigit().foregroundStyle(.secondary).fixedSize()
            }
            .padding(.vertical, 7)
        }
        .listStyle(.inset)
        .overlay {
            if events.isEmpty {
                ContentUnavailableView {
                    Label(issuesOnly ? String(localized: "没有发现问题") : String(localized: "暂无匹配的操作"),
                          systemImage: issuesOnly ? "checkmark.circle" : "list.bullet.rectangle")
                } description: {
                    Text("运行日志只在应用打开期间保留。已保存的文件请在导入记录中查找。")
                } actions: {
                    Button("查看记录") { state.show(.all) }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    TextField("搜索", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("搜索")
                    Toggle("只看问题", isOn: $issuesOnly).toggleStyle(.checkbox)
                    Button("重新检查", systemImage: "arrow.clockwise", action: model.scanNow)
                        .disabled(!model.canScan).help("立即检查已挂载设备")
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                Divider()
            }.background(.bar)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Text("本次启动以来最近的 60 项操作")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(.bar)
        }
    }

    private func status(_ event: TransferEvent) -> (String, Color) {
        if event.sourceRemoval == .failed { return ("exclamationmark.triangle.fill", .orange) }
        switch event.status {
        case .imported: return ("checkmark.circle.fill", .green)
        case .staged: return ("tray.full", .orange)
        case .skipped: return ("forward.end", .secondary)
        case .failed: return ("exclamationmark.triangle.fill", .red)
        }
    }
}
