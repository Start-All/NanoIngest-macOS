import Foundation
import NanoIngestCore

extension AppModel {
    func requestRetransfer(recordIDs: Set<UUID>) { modify(.retry, selected: recordIDs) }
    func cancelRetransfer(recordIDs: Set<UUID>) { modify(.cancel, selected: recordIDs) }
    func removeLedgerRecords(recordIDs: Set<UUID>) { modify(.remove, selected: recordIDs) }

    private enum LedgerAction { case retry, cancel, remove }

    private func modify(_ action: LedgerAction, selected: Set<UUID>) {
        guard !selected.isEmpty, canChangeFolders else { return }
        if action == .retry {
            let rules = Dictionary(uniqueKeysWithValues: configuration.profiles.map { ($0.id, $0) })
            let records = ledgerRecords.filter { selected.contains($0.id) }
            guard records.count == selected.count, records.allSatisfy({ record in
                guard let rule = rules[record.profileID], rule.isPaired else { return false }
                return (rule.destination.displayPath as NSString).expandingTildeInPath == record.destinationIdentity
            }) else {
                presentedError = String(localized: "原导入规则或目标不可用。请恢复原设置后再请求重传。")
                return
            }
        }
        maintenanceTask = Task {
            defer { maintenanceTask = nil }
            do {
                switch action {
                case .retry:
                    let count = try await database.requestRetry(recordIDs: selected)
                    statusText = String(localized: "已请求重新传输")
                    detailText = String(localized: "\(count) 个文件将在对应 Nano 下次连接时原子覆盖原目标")
                case .cancel:
                    let count = try await database.cancelRetry(recordIDs: selected)
                    statusText = String(localized: "已取消重新传输")
                    detailText = String(localized: "\(count) 条账本记录已恢复正常去重")
                case .remove:
                    let count = try await database.removeRecords(recordIDs: selected)
                    statusText = String(localized: "已修改导入账本")
                    detailText = String(localized: "移除了 \(count) 条记录；没有删除任何素材文件")
                }
                refreshLedger()
            } catch {
                presentedError = error.localizedDescription
            }
        }
    }
}
