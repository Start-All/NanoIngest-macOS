import Foundation

public actor ImportDatabase {
    private let fileManager = FileManager.default
    private let ledgerURL: URL
    private let historyURL: URL
    private var ledger: [ImportLedgerRecord]
    private var history: [TransferEvent]

    public init(baseURL: URL? = nil) {
        let root = baseURL ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent("NanoIngest", isDirectory: true)
        ledgerURL = root.appendingPathComponent("ledger.json")
        historyURL = root.appendingPathComponent("history.json")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        ledger = (
            try? Data(contentsOf: ledgerURL)
        ).flatMap { try? decoder.decode([ImportLedgerRecord].self, from: $0) } ?? []
        history = (
            try? Data(contentsOf: historyURL)
        ).flatMap { try? decoder.decode([TransferEvent].self, from: $0) } ?? []
    }

    public func record(forQuickKey quickKey: String) -> ImportLedgerRecord? {
        ledger.first { $0.quickKey == quickKey }
    }

    public func stagedRecords(profileID: UUID) -> [ImportLedgerRecord] {
        ledger.filter { $0.profileID == profileID && $0.status == .staged }
    }

    public func stagedByteCount() -> Int64 {
        ledger
            .filter { $0.status == .staged }
            .reduce(0) { $0 + $1.sourceByteCount }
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

    public func appendHistory(_ event: TransferEvent) throws {
        history.insert(event, at: 0)
        if history.count > 2_000 {
            history.removeLast(history.count - 2_000)
        }
        try saveHistory()
    }

    public func historySnapshot(limit: Int = 500) -> [TransferEvent] {
        Array(history.prefix(max(0, limit)))
    }

    public func clearHistory() throws {
        history.removeAll()
        try saveHistory()
    }

    private func saveLedger() throws {
        try save(ledger, to: ledgerURL)
    }

    private func saveHistory() throws {
        try save(history, to: historyURL)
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
