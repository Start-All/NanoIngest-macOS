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

// The header indicator, grouping button and projection read the same sort state.
// "Show all" and opening a receipt can reset the query without replacing the table.
extension HistoryQuery {
    typealias Row = LedgerProjection.Row
    typealias Sort = KeyPathComparator<Row>

    var ordering: [Sort] {
        get {
            let direction: SortOrder = ascending ? .forward : .reverse
            switch order {
            case .folders: return []
            case .name: return [Sort(\.name, order: direction)]
            case .location: return [Sort(\.location, order: direction)]
            case .largest: return [Sort(\.bytes, order: direction)]
            case .status: return [Sort(\.status, order: direction)]
            case .newest: return [Sort(\.updated, order: direction)]
            }
        }
        set {
            guard let sort = newValue.first else {
                order = .folders
                ascending = false
                return
            }
            switch sort.keyPath {
            case \Row.name: order = .name
            case \Row.location: order = .location
            case \Row.bytes: order = .largest
            case \Row.status: order = .status
            default: order = .newest
            }
            ascending = sort.order == .forward
        }
    }
}

struct BrowserInput: Equatable {
    let generation: UUID
    let query: HistoryQuery
    let names: [UUID: String]
    let screen: Workspace

    @MainActor
    init(model: AppModel, state: LibraryState) {
        generation = model.library.generation
        query = state.query
        screen = state.screen
        names = Dictionary(model.configuration.profiles.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }
}

@MainActor
final class BrowserResults: ObservableObject {
    @Published private(set) var snapshot = LedgerProjection()
    @Published private(set) var displayed: BrowserInput?
    @Published var confirmation: Change?

    struct Change: Identifiable {
        let id = UUID()
        let ids: Set<UUID>
        let remove: Bool
        let input: BrowserInput
    }

    // The toolbar lives across ledger/queue switches. Hide the other page's
    // rows and actions until the async projection for this page is ready.
    func snapshot(for screen: Workspace) -> LedgerProjection {
        displayed?.screen == screen ? snapshot : LedgerProjection()
    }

    func canEdit(model: AppModel, state: LibraryState) -> Bool {
        model.canChangeFolders && displayed == BrowserInput(model: model, state: state)
    }

    func update(from model: AppModel, state: LibraryState, input: BrowserInput) async {
        guard !Task.isCancelled, input == BrowserInput(model: model, state: state) else { return }
        if !input.query.text.isEmpty {
            do { try await Task.sleep(for: .milliseconds(125)) } catch { return }
        }
        let records = model.ledgerRecords
        let profiles = model.configuration.profiles
        let result = await Task.detached(priority: .userInitiated) {
            LedgerProjection(records: records, profiles: profiles, query: input.query)
        }.value
        guard !Task.isCancelled, input == BrowserInput(model: model, state: state) else { return }
        state.selected = state.selected.filter { id in
            // A selected folder must not silently include a different set of files.
            if case .file(let key) = id { return result.visible.contains(key) }
            return false
        }
        snapshot = result
        displayed = input
    }

    func validate(_ change: Change, model: AppModel, state: LibraryState) -> Bool {
        // A queued file may have been delivered while its removal dialog was open.
        guard change.input == displayed, canEdit(model: model, state: state),
              !change.ids.isEmpty, change.ids.isSubset(of: snapshot.visible) else {
            model.presentedError = String(localized: "导入状态或列表已变化。请重新选择要处理的文件。")
            return false
        }
        return true
    }

    func confirm(_ change: Change, model: AppModel, state: LibraryState) -> Alert {
        let count = change.ids.count
        if change.remove {
            return Alert(title: Text("移除 \(count) 条导入记录？"),
                         message: Text("所有文件都会保留。移除后，相关本地副本不会再自动补传，相机中的原件也可能被再次导入。"),
                         primaryButton: .destructive(Text("移除记录")) {
                             guard self.validate(change, model: model, state: state) else { return }
                             model.removeLedgerRecords(recordIDs: change.ids)
                             state.selected = []
                         }, secondaryButton: .cancel())
        }
        return Alert(title: Text("重新传输 \(count) 个文件？"),
                     message: Text("下次连接原相机时，将用原件替换目标中的文件。请先保留需要的旧副本。"),
                     primaryButton: .destructive(Text("请求重传")) {
                         guard self.validate(change, model: model, state: state) else { return }
                         model.requestRetransfer(recordIDs: change.ids)
                     }, secondaryButton: .cancel())
    }
}
