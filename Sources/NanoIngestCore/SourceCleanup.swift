import Foundation

/// Only remove a camera file once all rules that saw it have finished. Every one
/// must have requested deletion and still have its own verified, recorded copy.
struct SourceCleanup {
    private struct Receipt {
        let root: MediaFolder
        let path: String
        let stamp: FileStamp

        func checkedFile() throws -> MediaFile {
            guard root.isCurrentRoot() else { throw MediaFile.changed }
            let file = try root.file(path)
            try file.requireUnchanged(stamp)
            return file
        }
    }

    private struct Candidate {
        let original: Receipt
        let eventIndex: Int
        var copies: [Receipt] = []
    }

    private var keep = Set<String>()
    private var pending: [String: Candidate] = [:]
    var incompleteScan = false

    mutating func protect(_ clip: CameraClip) {
        keep.insert(clip.relativePath)
        pending.removeValue(forKey: clip.relativePath)
    }

    mutating func consider(_ clip: CameraClip, plan: ImportPlan, source: MediaFolder,
                           target: MediaFolder, row: ImportLedgerRecord, result: CopyResult, eventIndex: Int) {
        guard !keep.contains(clip.relativePath), plan.profile.deleteSourceAfterVerifiedImport,
              result.action == .written, result.check == .sha256 else {
            protect(clip)
            return
        }
        let original = Receipt(root: source, path: clip.pathInFolder, stamp: plan.stamp)
        let copy = Receipt(root: target, path: row.destinationRelativePath, stamp: result.destinationStamp)
        pending[clip.relativePath, default: Candidate(original: original, eventIndex: eventIndex)].copies.append(copy)
    }

    func apply(to events: inout [TransferEvent]) {
        guard !incompleteScan else { return }
        for candidate in pending.values {
            if Task.isCancelled { return }
            do {
                for copy in candidate.copies {
                    guard copy.root.isCurrentRoot() else { throw MediaFile.changedDestination }
                    try copy.root.file(copy.path).requireDestination(copy.stamp)
                }
                let file = try candidate.original.checkedFile()
                try file.remove(ifUnchanged: candidate.original.stamp)
                events[candidate.eventIndex].sourceRemoval = .removed
                events[candidate.eventIndex].message += String(localized: "；源文件已按设置删除")
            } catch {
                events[candidate.eventIndex].sourceRemoval = .failed
                events[candidate.eventIndex].message += String(localized: "；但无法删除源文件：\(error.localizedDescription)")
            }
        }
    }
}
