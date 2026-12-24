import Foundation
import NanoIngestCore

/// Byte counters come from the transfer thread. Delayed UI delivery must not
/// inflate throughput, and read-back must never inflate the imported byte count.
struct TransferRate: Sendable {
    struct Point: Identifiable, Equatable, Sendable {
        let uptime: TimeInterval
        let bytesPerSecond: Double
        let readBack: Bool
        var id: TimeInterval { uptime }
    }

    private(set) var samples: [Point] = []
    private(set) var lastProgress: TransferProgress?
    private var intervalStart: TimeInterval?
    private var accumulated = 0.0
    static let horizon: TimeInterval = 30
    var reading: Bool { lastProgress?.readBackBytes != nil }
    var current: Double? { samples.last?.readBack == reading ? samples.last?.bytesPerSecond : nil }
    var series: [Point] { samples.filter { $0.readBack == reading } }

    mutating func observe(_ update: TransferProgress, uptime: TimeInterval) {
        guard let start = intervalStart, let old = lastProgress else {
            intervalStart = uptime
            lastProgress = update
            return
        }
        guard uptime >= start else { return }
        if (update.readBackBytes != nil) != reading {
            intervalStart = uptime
            accumulated = 0
            lastProgress = update
            return
        }
        if update.profileID == old.profileID && update.filename == old.filename &&
            update.writingToQueue == old.writingToQueue {
            let offset = update.readBackBytes ?? update.completedBytes
            let prior = old.readBackBytes ?? old.completedBytes
            if offset > prior { accumulated += Double(offset - prior) }
        }
        lastProgress = update
        let elapsed = uptime - start
        guard elapsed >= 0.4 else { return }
        samples.append(Point(uptime: uptime, bytesPerSecond: accumulated / elapsed, readBack: reading))
        samples.removeAll { uptime - $0.uptime > Self.horizon }
        accumulated = 0
        intervalStart = uptime
    }
}

struct TransferStatistics: Sendable {
    private(set) var startedAt: Date?
    private(set) var finishedAt: Date?
    private(set) var profileID: UUID?
    private(set) var resuming = false
    private(set) var rate = TransferRate()
    private(set) var imported = 0
    private(set) var staged = 0
    private(set) var skipped = 0
    private(set) var matched = 0
    private(set) var verified = 0
    private(set) var sizeChecked = 0
    private(set) var unchecked = 0
    private(set) var failures = 0
    private(set) var removedOriginals = 0
    private(set) var cleanupFailures = 0
    private(set) var bytes: Int64 = 0
    private(set) var recent: [ImportLedgerRecord] = []
    var copies: Int { imported + staged }

    mutating func begin(profileID: UUID, resuming: Bool, date: Date = Date()) {
        self = TransferStatistics()
        self.profileID = profileID
        self.resuming = resuming
        startedAt = date
    }

    mutating func observe(_ update: TransferProgress, uptime: TimeInterval) {
        profileID = update.profileID ?? profileID
        rate.observe(update, uptime: uptime)
    }

    /// Called after the ledger transaction succeeds, not on the final write
    /// progress event. An exception during verification never counts as a copy.
    mutating func stored(_ record: ImportLedgerRecord) {
        profileID = record.profileID
        switch record.status {
        case .imported: imported += 1
        case .staged: staged += 1
        case .skipped:
            skipped += 1
            if record.copyCheck == .identical { matched += 1 }
        case .failed: return
        }
        if record.status == .imported || record.status == .staged {
            switch record.copyCheck {
            case .sha256: verified += 1
            case .size: sizeChecked += 1
            case .unchecked: unchecked += 1
            default: break
            }
            let sum = bytes.addingReportingOverflow(record.sourceByteCount)
            bytes = sum.overflow ? Int64.max : sum.partialValue
        }
        recent.insert(record, at: 0)
        if recent.count > 5 { recent.removeLast() }
    }

    mutating func finish(_ events: [TransferEvent], date: Date = Date()) {
        if startedAt == nil || finishedAt != nil {
            guard let first = events.first else { return }
            begin(profileID: first.profileID, resuming: false, date: first.timestamp)
        }
        failures = events.filter { $0.status == .failed }.count
        removedOriginals = events.filter { $0.sourceRemoval == .removed }.count
        cleanupFailures = events.filter { $0.sourceRemoval == .failed }.count
        finishedAt = date
    }
}

extension TransferStatistics {
    var verificationSummary: String {
        guard copies > 0 else { return String(localized: "未写入新副本") }
        if verified == copies {
            return String(localized: "\(verified) / \(copies) 已通过 SHA-256")
        }
        var results: [String] = []
        if verified > 0 { results.append(String(localized: "\(verified) 个通过 SHA-256")) }
        if sizeChecked > 0 { results.append(String(localized: "\(sizeChecked) 个大小一致")) }
        if unchecked > 0 { results.append(String(localized: "\(unchecked) 个未回读")) }
        let unknown = copies - verified - sizeChecked - unchecked
        if unknown > 0 { results.append(String(localized: "\(unknown) 个未记录")) }
        return results.joined(separator: " · ")
    }

    var completionSummary: String {
        var details: [String] = []
        if imported > 0 {
            details.append(resuming ? String(localized: "已补传 \(imported) 个文件")
                                    : String(localized: "已导入 \(imported) 个文件"))
        }
        if staged > 0 { details.append(String(localized: "已暂存 \(staged) 个文件")) }
        if skipped > 0 { details.append(String(localized: "已跳过 \(skipped) 个文件")) }
        if copies > 0 { details.append(verificationSummary) }
        if removedOriginals == 1 {
            details.append(String(localized: "已按规则删除 1 个原件"))
        } else if removedOriginals > 1 {
            details.append(String(localized: "已按规则删除 \(removedOriginals) 个原件"))
        }
        return details.joined(separator: " · ")
    }
}
