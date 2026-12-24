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

    func testNewestReceiptsWinWhenTimestampsHaveTheSameSecond() {
        // The persisted time has second precision, so a burst often has identical dates.
        let entries = (1...7).map { entry("Clip-\($0).mp4") }
        XCTAssertEqual(LedgerSummary(entries).recent.map(\.id), entries.suffix(5).reversed().map(\.id))
        let newest = LedgerProjection(records: entries, query: HistoryQuery(order: .newest))
        XCTAssertEqual(newest.rows.map(\.id), entries.reversed().map { .file($0.id) })
        let oldest = LedgerProjection(records: entries, query: HistoryQuery(order: .newest, ascending: true))
        XCTAssertEqual(oldest.rows.map(\.id), entries.map { .file($0.id) })
    }

    @MainActor
    func testSortingFollowsCurrentQueryAfterShowingAllOrRegrouping() {
        let state = LibraryState()
        state.show(.all)
        state.query.ordering = [.init(\.bytes, order: .forward)]
        XCTAssertEqual(state.query.order, .largest)
        XCTAssertTrue(state.query.ascending)
        state.query.ordering = []
        XCTAssertEqual(state.query.order, .folders)
        state.show(.all)
        XCTAssertEqual(state.query.ordering, [.init(\.updated, order: .reverse)])
        for order in [HistoryOrder.name, .status, .location, .newest, .largest] {
            let original = HistoryQuery(order: order, ascending: true)
            var copy = HistoryQuery()
            copy.ordering = original.ordering
            XCTAssertEqual(copy, original)
        }
    }

    @MainActor
    func testSharedBrowserNeverShowsTheOtherPagesRowsDuringNavigation() async {
        let model = AppModel(preview: AppConfiguration(profiles: [profile]))
        let imported = entry("Imported.mp4")
        let staged = entry("Pending.mp4", status: .staged)
        model.ledgerRecords = [imported, staged]
        let state = LibraryState()
        let results = BrowserResults()
        state.navigate(.history)
        let ledger = BrowserInput(model: model, state: state)
        await results.update(from: model, state: state, input: ledger)
        XCTAssertEqual(results.snapshot(for: state.screen).visible, [imported.id, staged.id])

        state.selected = [.file(imported.id)]
        state.inspector = true
        state.navigate(.queue)
        XCTAssertTrue(state.selected.isEmpty)
        XCTAssertFalse(state.inspector)
        XCTAssertTrue(results.snapshot(for: state.screen).rows.isEmpty)
        XCTAssertFalse(results.canEdit(model: model, state: state))
        let queue = BrowserInput(model: model, state: state)
        await results.update(from: model, state: state, input: queue)
        XCTAssertEqual(results.snapshot(for: state.screen).visible, [staged.id])

        state.inspect(imported)
        XCTAssertTrue(results.snapshot(for: state.screen).rows.isEmpty)
        await results.update(from: model, state: state, input: ledger)
        await results.update(from: model, state: state, input: queue)
        XCTAssertTrue(state.inspector)
        XCTAssertEqual(state.selected, [.file(imported.id)])
        XCTAssertEqual(results.snapshot(for: state.screen).visible, [imported.id, staged.id])
    }

    @MainActor
    func testCannotEditOldResultsWhileSearchOrLedgerChanges() async {
        let model = AppModel(preview: AppConfiguration(profiles: [profile]))
        let a = entry("A.mp4")
        let b = entry("B.mov")
        model.ledgerRecords = [a, b]
        let state = LibraryState()
        state.show(.all)
        let results = BrowserResults()
        let original = BrowserInput(model: model, state: state)
        await results.update(from: model, state: state, input: original)
        XCTAssertTrue(results.canEdit(model: model, state: state))
        state.selected = [.file(a.id), .file(b.id)]
        state.query.text = "B.mov"
        XCTAssertFalse(results.canEdit(model: model, state: state))
        await results.update(from: model, state: state, input: BrowserInput(model: model, state: state))
        XCTAssertEqual(state.selected, [.file(b.id)])
        XCTAssertTrue(results.canEdit(model: model, state: state))
        await results.update(from: model, state: state, input: original)
        XCTAssertEqual(results.snapshot.visible, [b.id])
        model.ledgerRecords = [a]
        XCTAssertFalse(results.canEdit(model: model, state: state))
        await results.update(from: model, state: state, input: BrowserInput(model: model, state: state))
        XCTAssertTrue(state.selected.isEmpty)
        state.navigate(.monitor)
        XCTAssertFalse(results.canEdit(model: model, state: state))
    }

    @MainActor
    func testDeliveryInvalidatesPreviouslyOfferedRemovalEvenForSameID() async {
        let model = AppModel(preview: AppConfiguration(profiles: [profile]))
        var receipt = entry("Queued.mov", status: .staged)
        model.ledgerRecords = [receipt]
        let state = LibraryState()
        state.show(.all)
        let results = BrowserResults()
        let input = BrowserInput(model: model, state: state)
        await results.update(from: model, state: state, input: input)
        let pending = BrowserResults.Change(ids: [receipt.id], remove: true, input: input)
        XCTAssertTrue(results.validate(pending, model: model, state: state))
        receipt.status = .imported
        model.ledgerRecords = [receipt]
        await results.update(from: model, state: state, input: BrowserInput(model: model, state: state))
        XCTAssertFalse(results.validate(pending, model: model, state: state))
        XCTAssertNotNil(model.presentedError)
    }
}
