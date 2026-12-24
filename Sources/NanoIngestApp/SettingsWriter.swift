import Darwin
import Foundation
import NanoIngestCore

/// Coalesce text edits on one serial writer. A final synchronous save is used only
/// for explicit replacements and application termination, never for each keystroke.
@MainActor
final class SettingsWriter {
    let file: SettingsFile
    private let queue = DispatchQueue(label: "NanoIngest.settings", qos: .utility)
    private var delayed: DispatchWorkItem?
    private var pending: AppConfiguration?
    private var generation = 0
    private var resetting = false

    init(file: SettingsFile) {
        self.file = file
    }

    func enqueue(_ snapshot: AppConfiguration, failure: @escaping @MainActor (String) -> Void) {
        // A late binding update must not resurrect the pre-reset configuration.
        guard !resetting else { return }
        cancelPending()
        pending = snapshot
        let work = DispatchWorkItem { [weak self, generation, file] in
            let result = Result { try file.save(snapshot) }
            Task { @MainActor [weak self] in
                guard let self, generation == self.generation else { return }
                switch result {
                case .success: self.pending = nil
                case .failure(let error): failure(error.localizedDescription)
                }
                self.delayed = nil
            }
        }
        delayed = work
        queue.asyncAfter(deadline: .now() + .milliseconds(350), execute: work)
    }

    func flush() throws {
        guard let pending else { return }
        try replace(with: pending)
    }

    func replace(with snapshot: AppConfiguration) throws {
        guard !resetting else { throw POSIXError(.EBUSY) }
        cancelPending()
        try queue.sync { try file.save(snapshot) }
        pending = nil
    }

    /// A reset must not erase the ledger if the new settings cannot be written.
    /// Save the original bytes (even for a malformed configuration) so a failed
    /// ledger reset can restore the exact settings that referenced its queue.
    func reset(to initial: AppConfiguration, database: ImportDatabase) async throws {
        try flush()
        let original: Data?
        do {
            original = try Data(contentsOf: file.url)
        } catch CocoaError.fileReadNoSuchFile {
            original = nil
        }
        try replace(with: initial)
        resetting = true
        defer { resetting = false }
        do {
            try await database.reset()
        } catch {
            if let original {
                try PrivateFileStore.replace(original, at: file.url)
            } else if unlink(file.url.path) != 0 && errno != ENOENT {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            throw error
        }
    }

    private func cancelPending() {
        generation &+= 1
        delayed?.cancel()
        delayed = nil
    }
}
