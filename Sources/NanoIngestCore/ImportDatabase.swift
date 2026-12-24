import Darwin
import Foundation

enum LedgerIssue: LocalizedError {
    case invalid

    var errorDescription: String? {
        String(localized: "无法读取导入账本。已暂停传输并保留原文件，请先检查数据文件夹里的 ledger.json。")
    }
}

/// Keep a whole import or queue pass exclusive across suspension points. An actor alone
/// only protects individual calls and can allow two scans to copy the same clip.
actor TransferSessions {
    private var occupied = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func perform<T: Sendable>(_ operation: @Sendable () async throws -> T) async rethrows -> T {
        if occupied {
            await withCheckedContinuation { waiting.append($0) }
        }
        occupied = true
        defer {
            if waiting.isEmpty {
                occupied = false
            } else {
                waiting.removeFirst().resume()
            }
        }
        return try await operation()
    }
}

public actor ImportDatabase {
    nonisolated let sessions = TransferSessions()
    private let ledgerURL: URL
    private let legacyHistoryURL: URL
    private let persist: @Sendable (Data, URL) throws -> Void
    private var index = LedgerIndex()
    private var loaded = false
    private var problem: LedgerIssue?
    private var ordered: [ImportLedgerRecord]?

    public init(baseURL: URL? = nil) {
        let root = baseURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NanoIngest", isDirectory: true)
        self.init(baseURL: root) { try PrivateFileStore.replace($0, at: $1) }
    }

    init(baseURL: URL, persist: @escaping @Sendable (Data, URL) throws -> Void) {
        ledgerURL = baseURL.appendingPathComponent("ledger.json")
        legacyHistoryURL = baseURL.appendingPathComponent("history.json")
        self.persist = persist
    }

    /// Opening a large file is deferred to the database actor, away from the main thread.
    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        do {
            let bytes = try Data(contentsOf: ledgerURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            index = try LedgerIndex(decoder.decode([ImportLedgerRecord].self, from: bytes))
        } catch CocoaError.fileReadNoSuchFile {
            // First launch.
        } catch {
            problem = .invalid
        }
    }

    public var readError: String? {
        loadIfNeeded()
        return problem?.localizedDescription
    }

    public func record(forQuickKey quickKey: String) -> ImportLedgerRecord? {
        loadIfNeeded()
        return index.record(for: quickKey)
    }

    public func ledgerSnapshot() -> [ImportLedgerRecord] {
        loadIfNeeded()
        if let ordered { return ordered }
        let result = index.rows.sorted(by: ImportLedgerRecord.orderedByDestination)
        ordered = result
        return result
    }

    public func stagedRecords(profileID: UUID) -> [ImportLedgerRecord] {
        queue(for: [profileID])[profileID] ?? []
    }

    func queue(for profileIDs: Set<UUID>) -> [UUID: [ImportLedgerRecord]] {
        loadIfNeeded()
        return Dictionary(grouping: index.rows.filter {
            $0.status == .staged && profileIDs.contains($0.profileID)
        }, by: \.profileID)
    }

    public func stagedByteCount() -> Int64 {
        loadIfNeeded()
        return index.stagedBytes
    }

    public func stagedRecordCount(profileIDs: Set<UUID>) -> Int {
        loadIfNeeded()
        return index.rows.lazy.filter { $0.status == .staged && profileIDs.contains($0.profileID) }.count
    }

    public func upsert(_ record: ImportLedgerRecord) async throws {
        try await sessions.perform { try await self.storeInSession(record) }
    }

    // The transfer engine already holds the session across its entire pass.
    func storeInSession(_ record: ImportLedgerRecord) throws {
        _ = try change { candidate in
            try candidate.upsert(record)
            return 1
        }
    }

    @discardableResult
    public func requestRetry(recordIDs: Set<UUID>) async throws -> Int {
        try await sessions.perform {
            try await self.change { try $0.setRetry(true, for: recordIDs, now: Date()) }
        }
    }

    @discardableResult
    public func cancelRetry(recordIDs: Set<UUID>) async throws -> Int {
        try await sessions.perform {
            try await self.change { try $0.setRetry(false, for: recordIDs, now: Date()) }
        }
    }

    @discardableResult
    public func removeRecords(recordIDs: Set<UUID>) async throws -> Int {
        try await sessions.perform {
            try await self.change { try $0.remove(recordIDs) }
        }
    }

    public func reset() async throws {
        try await sessions.perform { try await self.clearLedger() }
    }

    private func clearLedger() throws {
        // Never recurse into a directory that happens to be named like a ledger.
        if unlink(ledgerURL.path) != 0, errno != ENOENT {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        index = LedgerIndex()
        ordered = nil
        loaded = true
        problem = nil
        _ = unlink(legacyHistoryURL.path)
    }

    // Do not change the in-memory deduplication keys or retry flags until all writes succeed.
    private func change(_ update: @Sendable (inout LedgerIndex) throws -> Int) throws -> Int {
        loadIfNeeded()
        if let problem { throw problem }
        var next = index
        let count = try update(&next)
        guard count > 0 else { return 0 }
        try persist(next.json(), ledgerURL)
        index = next
        ordered = nil
        return count
    }
}
