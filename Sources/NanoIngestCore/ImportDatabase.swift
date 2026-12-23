import Foundation

public actor ImportDatabase {
    private let fileManager = FileManager.default
    private let ledgerURL: URL
    private let legacyHistoryURL: URL
    private var ledger: [ImportLedgerRecord]

    public init(baseURL: URL? = nil) {
        let root = baseURL ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent("NanoIngest", isDirectory: true)
        ledgerURL = root.appendingPathComponent("ledger.json")
        legacyHistoryURL = root.appendingPathComponent("history.json")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        ledger = (
            try? Data(contentsOf: ledgerURL)
        ).flatMap { try? decoder.decode([ImportLedgerRecord].self, from: $0) } ?? []
    }

    public func record(forQuickKey quickKey: String) -> ImportLedgerRecord? {
        ledger.first { $0.quickKey == quickKey }
    }

    public func ledgerSnapshot() -> [ImportLedgerRecord] {
        ledger.sorted { first, second in
            if first.destinationIdentity != second.destinationIdentity {
                return first.destinationIdentity.localizedStandardCompare(
                    second.destinationIdentity
                ) == .orderedAscending
            }
            if first.destinationRelativePath != second.destinationRelativePath {
                return first.destinationRelativePath.localizedStandardCompare(
                    second.destinationRelativePath
                ) == .orderedAscending
            }
            return first.updatedAt > second.updatedAt
        }
    }

    public func stagedRecords(profileID: UUID) -> [ImportLedgerRecord] {
        ledger.filter { $0.profileID == profileID && $0.status == .staged }
    }

    public func stagedByteCount() -> Int64 {
        ledger
            .filter { $0.status == .staged }
            .reduce(0) { $0 + $1.sourceByteCount }
    }

    public func stagedRecordCount(profileIDs: Set<UUID>) -> Int {
        ledger.filter {
            $0.status == .staged && profileIDs.contains($0.profileID)
        }.count
    }

    public func upsert(_ record: ImportLedgerRecord) throws {
        if let index = ledger.firstIndex(where: {
            $0.id == record.id || $0.quickKey == record.quickKey
        }) {
            ledger[index] = record
        } else {
            ledger.append(record)
        }
        try saveLedger()
    }

    @discardableResult
    public func requestRetry(recordIDs: Set<UUID>) throws -> Int {
        let requestedAt = Date()
        var changed = 0
        for index in ledger.indices
        where recordIDs.contains(ledger[index].id)
            && ledger[index].retryRequestedAt == nil
            && (ledger[index].status == .imported
                || ledger[index].status == .skipped) {
            ledger[index].retryRequestedAt = requestedAt
            ledger[index].updatedAt = requestedAt
            changed += 1
        }
        if changed > 0 {
            try saveLedger()
        }
        return changed
    }

    @discardableResult
    public func cancelRetry(recordIDs: Set<UUID>) throws -> Int {
        let updatedAt = Date()
        var changed = 0
        for index in ledger.indices
        where recordIDs.contains(ledger[index].id)
            && ledger[index].retryRequestedAt != nil {
            guard ledger[index].status == .imported
                || ledger[index].status == .skipped else {
                continue
            }
            ledger[index].retryRequestedAt = nil
            ledger[index].updatedAt = updatedAt
            changed += 1
        }
        if changed > 0 {
            try saveLedger()
        }
        return changed
    }

    @discardableResult
    public func removeRecords(recordIDs: Set<UUID>) throws -> Int {
        let originalCount = ledger.count
        ledger.removeAll { recordIDs.contains($0.id) }
        let removed = originalCount - ledger.count
        if removed > 0 {
            try saveLedger()
        }
        return removed
    }

    public func reset() throws {
        if fileManager.fileExists(atPath: ledgerURL.path) {
            try fileManager.removeItem(at: ledgerURL)
        }
        ledger.removeAll()
        if fileManager.fileExists(atPath: legacyHistoryURL.path) {
            try? fileManager.removeItem(at: legacyHistoryURL)
        }
    }

    private func saveLedger() throws {
        try save(ledger, to: ledgerURL)
    }

    private func save<T: Encodable>(_ value: T, to url: URL) throws {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
