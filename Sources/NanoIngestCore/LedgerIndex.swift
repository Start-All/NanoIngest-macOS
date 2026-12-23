import Foundation

/// Array order is the queue order on disk. ID and quick-key lookups never scan that array.
struct LedgerIndex {
    private(set) var rows: [ImportLedgerRecord] = []
    private(set) var stagedBytes: Int64 = 0
    private var ids: [UUID: Int] = [:]
    private var keys: [String: Int] = [:]
    private var encoded: [Data] = []

    init() {}

    init(_ values: [ImportLedgerRecord]) throws {
        let encoder = Self.encoder()
        for value in values {
            guard ids[value.id] == nil, keys[value.quickKey] == nil else { throw LedgerIssue.invalid }
            try append(value, encoded: encoder.encode(value))
        }
    }

    func record(for key: String) -> ImportLedgerRecord? {
        keys[key].map { rows[$0] }
    }

    // Encode a single changed row. The persisted format remains the original ISO 8601 JSON array.
    mutating func upsert(_ row: ImportLedgerRecord) throws {
        let bytes = try Self.encoder().encode(row)
        let idMatch = ids[row.id]
        let keyMatch = keys[row.quickKey]
        if let idMatch, let keyMatch, idMatch != keyMatch { throw LedgerIssue.invalid }
        guard let i = idMatch ?? keyMatch else {
            try append(row, encoded: bytes)
            return
        }
        let previous = rows[i]
        let remaining = stagedBytes - (previous.status == .staged ? previous.sourceByteCount : 0)
        stagedBytes = try Self.stagedSize(adding: row, to: remaining)
        if previous.quickKey != row.quickKey {
            keys.removeValue(forKey: previous.quickKey)
            keys[row.quickKey] = i
        }
        if previous.id != row.id {
            ids.removeValue(forKey: previous.id)
            ids[row.id] = i
        }
        rows[i] = row
        encoded[i] = bytes
    }

    mutating func setRetry(_ requested: Bool, for selection: Set<UUID>, now: Date) throws -> Int {
        var changed = 0
        let encoder = Self.encoder()
        for id in selection {
            guard let i = ids[id], rows[i].canRequestRetryOrCancel,
                  (rows[i].retryRequestedAt != nil) != requested else { continue }
            rows[i].retryRequestedAt = requested ? now : nil
            rows[i].updatedAt = now
            encoded[i] = try encoder.encode(rows[i])
            changed += 1
        }
        return changed
    }

    mutating func remove(_ selection: Set<UUID>) throws -> Int {
        var kept = LedgerIndex()
        for (i, row) in rows.enumerated() where !selection.contains(row.id) {
            try kept.append(row, encoded: encoded[i])
        }
        let removed = rows.count - kept.rows.count
        self = kept
        return removed
    }

    func json() -> Data {
        var result = Data(capacity: encoded.reduce(2) { $0 + $1.count + 1 })
        result.append(0x5b)
        for (i, row) in encoded.enumerated() {
            if i > 0 { result.append(0x2c) }
            result.append(row)
        }
        result.append(0x5d)
        return result
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private mutating func append(_ row: ImportLedgerRecord, encoded data: Data) throws {
        stagedBytes = try Self.stagedSize(adding: row, to: stagedBytes)
        ids[row.id] = rows.count
        keys[row.quickKey] = rows.count
        rows.append(row)
        encoded.append(data)
    }

    private static func stagedSize(adding row: ImportLedgerRecord, to total: Int64) throws -> Int64 {
        guard row.sourceByteCount >= 0 else { throw LedgerIssue.invalid }
        guard row.status == .staged else { return total }
        let (sum, overflow) = total.addingReportingOverflow(row.sourceByteCount)
        guard !overflow else { throw LedgerIssue.invalid }
        return sum
    }
}

extension ImportLedgerRecord {
    public var canRequestRetryOrCancel: Bool { status == .imported || status == .skipped }

    var suppressesImport: Bool {
        status == .staged || (canRequestRetryOrCancel && retryRequestedAt == nil)
    }

    static func orderedByDestination(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.destinationIdentity != rhs.destinationIdentity {
            return lhs.destinationIdentity.localizedStandardCompare(rhs.destinationIdentity) == .orderedAscending
        }
        if lhs.destinationRelativePath != rhs.destinationRelativePath {
            return lhs.destinationRelativePath.localizedStandardCompare(rhs.destinationRelativePath) == .orderedAscending
        }
        return lhs.updatedAt > rhs.updatedAt
    }
}
