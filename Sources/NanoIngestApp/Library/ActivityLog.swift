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
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: status(event).0)
                    .foregroundStyle(status(event).1)
                    .font(.title3)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 5) {
                    Text(event.profileName + " · " + (event.sourcePath as NSString).lastPathComponent)
                        .font(.headline).lineLimit(1).truncationMode(.middle)
                    Text(event.message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text(event.destinationPath).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.middle)
                }
                .textSelection(.enabled)
                Spacer()
                Text(event.timestamp, format: .dateTime.hour().minute().second())
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.vertical, 7)
        }
        .listStyle(.inset)
        .navigationSubtitle(String(localized: "本次启动以来最近的 60 项操作"))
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
        .searchable(text: $search, placement: .toolbar, prompt: Text("搜索"))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Toggle("只看问题", systemImage: "exclamationmark.triangle", isOn: $issuesOnly)
                    .help("只看问题")
                Button("重新检查", systemImage: "arrow.clockwise", action: model.scanNow)
                    .disabled(!model.canScan).help("重新检查")
            }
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
