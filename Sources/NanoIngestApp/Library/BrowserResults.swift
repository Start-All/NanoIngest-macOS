import SwiftUI
import NanoIngestCore

extension HistoryFilter {
    var title: String {
        switch self {
        case .all: return String(localized: "所有文件")
        case .imported: return String(localized: "已导入")
        case .staged: return String(localized: "待补传")
        case .skipped: return String(localized: "已跳过")
        case .retry: return String(localized: "等待重传")
        }
    }
}

struct BrowserInput: Equatable {
    let generation: UUID
    let query: HistoryQuery
    let names: [UUID: String]
}

@MainActor
final class BrowserResults: ObservableObject {
    typealias Row = LedgerProjection.Row
    typealias Sort = KeyPathComparator<Row>
    @Published private(set) var snapshot = LedgerProjection()
    @Published private(set) var updating = true
    @Published var ordering = [Sort(\.updated, order: .reverse)]
    @Published var confirmation: Change?

    struct Change: Identifiable {
        let id = UUID()
        let ids: Set<UUID>
        let remove: Bool
    }

    func sort(_ query: inout HistoryQuery) {
        guard let sort = ordering.first else {
            query.order = .folders
            return
        }
        switch sort.keyPath {
        case \Row.name: query.order = .name
        case \Row.location: query.order = .location
        case \Row.bytes: query.order = .largest
        case \Row.status: query.order = .status
        default: query.order = .newest
        }
        query.ascending = sort.order == .forward
    }

    func update(from model: AppModel, state: LibraryState, input: BrowserInput) async {
        updating = true
        if !input.query.text.isEmpty {
            do { try await Task.sleep(for: .milliseconds(125)) } catch { return }
        }
        let records = model.ledgerRecords
        let profiles = model.configuration.profiles
        let result = await Task.detached(priority: .userInitiated) {
            LedgerProjection(records: records, profiles: profiles, query: input.query)
        }.value
        guard !Task.isCancelled, input.generation == model.library.generation,
              input.query == state.query else { return }
        state.selected = state.selected.filter { id in
            // A selected folder must not silently include a different set of files.
            if case .file(let key) = id { return result.visible.contains(key) }
            return false
        }
        snapshot = result
        updating = false
    }

    func confirm(_ change: Change, model: AppModel, state: LibraryState) -> Alert {
        let count = change.ids.count
        if change.remove {
            return Alert(title: Text("移除 \(count) 条导入记录？"),
                         message: Text("所有文件都会保留。移除后，相关本地副本不会再自动补传，相机中的原件也可能被再次导入。"),
                         primaryButton: .destructive(Text("移除记录")) {
                             model.removeLedgerRecords(recordIDs: change.ids)
                             state.selected = []
                         }, secondaryButton: .cancel())
        }
        return Alert(title: Text("重新传输 \(count) 个文件？"),
                     message: Text("下次连接原相机时，将用原件替换目标中的文件。请先保留需要的旧副本。"),
                     primaryButton: .destructive(Text("请求重传")) {
                         model.requestRetransfer(recordIDs: change.ids)
                     }, secondaryButton: .cancel())
    }
}
