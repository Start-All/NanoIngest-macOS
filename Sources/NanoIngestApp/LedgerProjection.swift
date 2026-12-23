import Foundation
import NanoIngestCore

/// Computed once when the ledger changes. Progress updates do not sort the
/// library or walk through it to count pending files.
struct LedgerSummary {
    let generation = UUID()
    private(set) var queued = [ImportLedgerRecord]()
    private(set) var recent = [ImportLedgerRecord]()
    private(set) var queuedBytes: Int64 = 0
    private(set) var retryCount = 0
    private(set) var importedCount = 0
    private(set) var skippedCount = 0

    init(_ records: [ImportLedgerRecord] = []) {
        for row in records {
            switch row.status {
            case .staged:
                queued.append(row)
                queuedBytes += row.sourceByteCount
            case .imported: importedCount += 1
            case .skipped: skippedCount += 1
            case .failed: break
            }
            if row.retryRequestedAt != nil { retryCount += 1 }
            if recent.count < 5 || row.updatedAt > recent[4].updatedAt {
                let position = recent.firstIndex { $0.updatedAt < row.updatedAt } ?? recent.count
                recent.insert(row, at: position)
                if recent.count > 5 { recent.removeLast() }
            }
        }
    }
}

enum HistoryFilter: CaseIterable, Hashable, Sendable {
    case all, imported, staged, skipped, retry

    func includes(_ record: ImportLedgerRecord) -> Bool {
        switch self {
        case .all: return true
        case .imported: return record.status == .imported
        case .staged: return record.status == .staged
        case .skipped: return record.status == .skipped
        case .retry: return record.retryRequestedAt != nil
        }
    }
}

enum HistoryOrder: CaseIterable, Hashable, Sendable { case folders, newest, largest }

struct HistoryQuery: Equatable, Sendable {
    var text = ""
    var filter: HistoryFilter = .all
    var order: HistoryOrder = .folders
}

struct LedgerProjection: Sendable {
    struct Folder: Identifiable, Sendable {
        struct ID: Hashable, Sendable {
            let destination: String
            let directories: [String]
        }
        let id: ID
        let title: String
        let records: Set<UUID>
    }

    enum Item: Identifiable, Sendable {
        enum ID: Hashable, Sendable { case folder(Folder.ID), file(UUID) }
        case folder(Folder)
        case file(ImportLedgerRecord)

        var id: ID {
            switch self {
            case .folder(let group): return .folder(group.id)
            case .file(let record): return .file(record.id)
            }
        }
    }

    struct Row: Identifiable, Sendable {
        let depth: Int
        let item: Item
        var id: Item.ID { item.id }
    }

    struct Selection {
        let all: Set<UUID>
        let retry: Set<UUID>
        let cancel: Set<UUID>
    }

    let rows: [Row]
    let visible: Set<UUID>
    private let retryable: Set<UUID>
    private let cancellable: Set<UUID>

    init(records: [ImportLedgerRecord] = [], profiles: [IngestProfile] = [], query: HistoryQuery = HistoryQuery()) {
        let names = Dictionary(profiles.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = records.filter { record in
            guard query.filter.includes(record) else { return false }
            guard !text.isEmpty else { return true }
            return [record.destinationRelativePath, record.sourceRelativePath, record.destinationIdentity,
                    record.sourceDeviceName, names[record.profileID] ?? ""].contains { $0.localizedStandardContains(text) }
        }
        visible = Set(matches.map(\.id))
        retryable = Set(matches.lazy.filter { $0.canRequestRetryOrCancel && $0.retryRequestedAt == nil }.map(\.id))
        cancellable = Set(matches.lazy.filter { $0.canRequestRetryOrCancel && $0.retryRequestedAt != nil }.map(\.id))
        if query.order == .folders {
            rows = Self.directoryRows(matches)
        } else {
            let sorted = matches.sorted {
                if query.order == .largest, $0.sourceByteCount != $1.sourceByteCount {
                    return $0.sourceByteCount > $1.sourceByteCount
                }
                return $0.updatedAt > $1.updatedAt
            }
            rows = sorted.map { Row(depth: 0, item: .file($0)) }
        }
    }

    func selected(_ ids: Set<UUID>) -> Selection {
        Selection(all: visible.intersection(ids), retry: retryable.intersection(ids), cancel: cancellable.intersection(ids))
    }

    func expandedRows(collapsing hidden: Set<Folder.ID>) -> [Row] {
        guard !hidden.isEmpty else { return rows }
        var collapsedAt: Int?
        return rows.filter { row in
            if let level = collapsedAt, row.depth > level { return false }
            collapsedAt = nil
            if case .folder(let folder) = row.item, hidden.contains(folder.id) { collapsedAt = row.depth }
            return true
        }
    }

    private final class Branch {
        var children = [String: Branch]()
        var files = [ImportLedgerRecord]()
        var ids = Set<UUID>()

        func child(_ key: String) -> Branch {
            if let existing = children[key] { return existing }
            let branch = Branch()
            children[key] = branch
            return branch
        }

        func flatten(_ path: Folder.ID?, into rows: inout [Row]) {
            let depth = path.map { $0.directories.count + 1 } ?? 0
            for name in children.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
                guard let child = children[name] else { continue }
                let key = Folder.ID(destination: path?.destination ?? name, directories: path.map { $0.directories + [name] } ?? [])
                let group = Folder(id: key, title: name, records: child.ids)
                rows.append(Row(depth: depth, item: .folder(group)))
                child.flatten(key, into: &rows)
            }
            for file in files { rows.append(Row(depth: depth, item: .file(file))) }
        }
    }

    /// The database already provides a stable, naturally sorted file order.
    /// Build a value snapshot for a lazy list and never re-filter on selection.
    private static func directoryRows(_ records: [ImportLedgerRecord]) -> [Row] {
        let root = Branch()
        for record in records {
            var node = root.child(record.destinationIdentity)
            node.ids.insert(record.id)
            for folder in record.destinationRelativePath.split(separator: "/").dropLast().prefix(64) {
                node = node.child(String(folder))
                node.ids.insert(record.id)
            }
            node.files.append(record)
        }
        var rows = [Row]()
        root.flatten(nil, into: &rows)
        return rows
    }
}
