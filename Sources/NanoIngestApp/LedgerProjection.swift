import Foundation
import NanoIngestCore

/// Computed once when the ledger changes. Progress updates do not sort the
/// library or walk through it to count pending files.
struct LedgerSummary {
    let generation = UUID()
    private(set) var queued = [ImportLedgerRecord]()
    private(set) var recent = [ImportLedgerRecord]()
    private(set) var queuedBytes: Int64 = 0
    private(set) var queuedByRule: [UUID: Int] = [:]
    private(set) var cameraRetryCount = 0

    init(_ records: [ImportLedgerRecord] = []) {
        for row in records {
            if row.status == .staged {
                queued.append(row)
                queuedBytes += row.sourceByteCount
                queuedByRule[row.profileID, default: 0] += 1
            } else if row.canRequestRetryOrCancel && row.retryRequestedAt != nil {
                cameraRetryCount += 1
            }
            // Ledger dates have second precision. Prefer later entries for ties.
            if recent.count < 5 || row.updatedAt >= recent[4].updatedAt {
                let position = recent.firstIndex { $0.updatedAt <= row.updatedAt } ?? recent.count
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

enum HistoryOrder: Hashable, Sendable { case folders, newest, largest, name, location, status }

struct HistoryQuery: Equatable, Sendable {
    var text = ""
    var filter: HistoryFilter = .all
    var order: HistoryOrder = .folders
    var ascending = false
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
        let item: Item
        var children: [Row]?
        var record: ImportLedgerRecord? {
            if case .file(let file) = item { return file }
            return nil
        }
        var name: String {
            switch item {
            case .folder(let folder): return folder.title
            case .file(let record): return record.name
            }
        }
        var bytes: Int64 { record?.sourceByteCount ?? 0 }
        var location: String { record?.locationName ?? "" }
        var updated: Date { record?.updatedAt ?? .distantPast }
        var status: String { record?.statusName ?? "" }
        var id: Item.ID { item.id }
    }

    struct Selection {
        let all: Set<UUID>
        let retry: Set<UUID>
        let cancel: Set<UUID>
    }

    let rows: [Row]
    let visible: Set<UUID>
    private let files: [UUID: ImportLedgerRecord]
    private let folders: [Folder.ID: Set<UUID>]
    private let retryable: Set<UUID>
    private let cancellable: Set<UUID>

    init(records: [ImportLedgerRecord] = [], profiles: [IngestProfile] = [], query: HistoryQuery = HistoryQuery()) {
        let names = Dictionary(profiles.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        var matches = records.filter { record in
            guard query.filter.includes(record) else { return false }
            guard !text.isEmpty else { return true }
            return [record.destinationRelativePath, record.sourceRelativePath, record.destinationIdentity,
                    record.sourceDeviceName, names[record.profileID] ?? ""].contains { $0.localizedStandardContains(text) }
        }
        visible = Set(matches.map(\.id))
        retryable = Set(matches.lazy.filter { $0.canRequestRetryOrCancel && $0.retryRequestedAt == nil }.map(\.id))
        cancellable = Set(matches.lazy.filter { $0.canRequestRetryOrCancel && $0.retryRequestedAt != nil }.map(\.id))
        files = Dictionary(uniqueKeysWithValues: matches.map { ($0.id, $0) })
        if query.order == .folders {
            var groups = [Folder.ID: Set<UUID>]()
            rows = Self.directoryRows(matches, members: &groups)
            folders = groups
        } else {
            folders = [:]
            let comparison = query.order
            // Stable sorting preserves ledger order within each second.
            if comparison == .newest && !query.ascending { matches.reverse() }
            rows = matches.sorted { lhs, rhs in
                let (a, b) = query.ascending ? (lhs, rhs) : (rhs, lhs)
                switch comparison {
                case .name: return a.name.localizedStandardCompare(b.name) == .orderedAscending
                case .largest: return a.sourceByteCount < b.sourceByteCount
                case .status: return a.statusName.localizedStandardCompare(b.statusName) == .orderedAscending
                case .location: return a.locationName.localizedStandardCompare(b.locationName) == .orderedAscending
                case .newest, .folders: return a.updatedAt < b.updatedAt
                }
            }.map { Row(item: .file($0)) }
        }
    }

    func record(_ id: UUID) -> ImportLedgerRecord? { files[id] }

    /// Folder membership only includes matches in this snapshot. Selecting
    /// both a folder and a child counts each file once.
    func selection(for items: Set<Item.ID>) -> Selection {
        var ids = Set<UUID>()
        for item in items {
            switch item {
            case .file(let id): ids.insert(id)
            case .folder(let id):
                if let members = folders[id] { ids.formUnion(members) }
            }
        }
        return selected(ids)
    }

    func selected(_ ids: Set<UUID>) -> Selection {
        Selection(all: visible.intersection(ids), retry: retryable.intersection(ids), cancel: cancellable.intersection(ids))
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

        func build(_ path: Folder.ID?, into members: inout [Folder.ID: Set<UUID>]) -> [Row] {
            var rows = [Row]()
            for name in children.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
                guard let child = children[name] else { continue }
                let key = Folder.ID(destination: path?.destination ?? name, directories: path.map { $0.directories + [name] } ?? [])
                members[key] = child.ids
                let folder = Folder(id: key, title: name, records: child.ids)
                rows.append(Row(item: .folder(folder), children: child.build(key, into: &members)))
            }
            rows.append(contentsOf: files.map { Row(item: .file($0)) })
            return rows
        }
    }

    private static func directoryRows(_ records: [ImportLedgerRecord], members: inout [Folder.ID: Set<UUID>]) -> [Row] {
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
        return root.build(nil, into: &members)
    }
}
