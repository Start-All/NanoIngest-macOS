import XCTest
import NanoIngestCore
@testable import NanoIngestApp

final class LedgerProjectionTests: XCTestCase {
    let profile = IngestProfile(name: "Daily camera")
    let date = Date(timeIntervalSince1970: 1_767_225_600)

    private func entry(_ key: String, root: String = "Media", bytes: Int64 = 100,
                       status: TransferStatus = .imported, retry: Bool = false) -> ImportLedgerRecord {
        ImportLedgerRecord(quickKey: key, profileID: profile.id, sourceDeviceName: "CameraDemo",
            sourceRelativePath: "DCIM/\(key)", sourceByteCount: bytes, sourceModifiedAt: date, contentSHA256: "",
            destinationIdentity: root, destinationRelativePath: key, status: status,
            retryRequestedAt: retry ? date : nil, updatedAt: date.addingTimeInterval(-Double(bytes)))
    }

    func testFolderSelectionDoesNotBleedIntoAnotherDestinationOrHiddenResults() throws {
        let a = entry("2026/A.mov")
        let b = entry("2026/May/B.mov", retry: true)
        let c = entry("2026/C.mov", root: "Other", retry: true)
        let d = entry("2026/May/D.mov", status: .staged, retry: true)
        let all = LedgerProjection(records: [a, b, c, d])
        let parent = try XCTUnwrap(all.rows.flatMap { $0.children ?? [] }.compactMap { row -> LedgerProjection.Folder? in
            if case .folder(let folder) = row.item, folder.id.destination == "Media",
               folder.title == "2026" { return folder }
            return nil
        }.first)
        XCTAssertEqual(parent.records, [a.id, b.id, d.id])
        let selection = all.selected(parent.records)
        XCTAssertEqual(selection.retry, [a.id])
        XCTAssertEqual(selection.cancel, [b.id])
        let mixed = all.selection(for: [.folder(parent.id), .file(a.id)])
        XCTAssertEqual(mixed.all, [a.id, b.id, d.id])
        let narrowed = LedgerProjection(records: [a,b,c,d], query: HistoryQuery(text: "b.MOV"))
        XCTAssertEqual(narrowed.selection(for: [.folder(parent.id)]).all, [b.id])
        XCTAssertEqual(narrowed.selected(parent.records).all, [b.id])
    }

    func testSearchByRuleSortByBytesAndSummarizeRetries() {
        let rows = [entry("a", bytes: 2, status: .skipped), entry("b", bytes: 120),
                    entry("c", bytes: 20, status: .staged, retry: true)]
        let largest = LedgerProjection(records: rows, profiles: [profile], query: HistoryQuery(text: "daily", order: .largest))
        XCTAssertEqual(largest.rows.map(\.id), [.file(rows[1].id), .file(rows[2].id), .file(rows[0].id)])
        let waiting = LedgerProjection(records: rows, query: HistoryQuery(filter: .retry))
        XCTAssertEqual(waiting.visible, [rows[2].id])
        let counts = LedgerSummary(rows)
        XCTAssertEqual(counts.cameraRetryCount, 0, "Queued retries already have a local copy")
        XCTAssertEqual(LedgerSummary(rows + [entry("d", retry: true)]).cameraRetryCount, 1)
        XCTAssertEqual(counts.queuedBytes, 20)
        XCTAssertEqual(counts.recent.map(\.id), [rows[0].id, rows[2].id, rows[1].id])
    }

    func testLargeHistoryOnlyKeepsTheFiveMostRecentForTheMenu() {
        let entries = (1...5_000).map { entry("Day/\($0).mp4", bytes: Int64($0)) }
        let summary = LedgerSummary(entries.reversed())
        XCTAssertEqual(summary.recent.map(\.id), entries.prefix(5).map(\.id))
        let tree = LedgerProjection(records: entries)
        XCTAssertEqual(tree.rows.count, 1)
        XCTAssertEqual(tree.rows.first?.children?.first?.children?.count, entries.count)
        XCTAssertEqual(tree.selected(tree.visible).retry.count, entries.count)
    }
}
