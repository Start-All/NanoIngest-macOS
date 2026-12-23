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

    init(file: SettingsFile) {
        self.file = file
    }

    func enqueue(_ snapshot: AppConfiguration, failure: @escaping @MainActor (String) -> Void) {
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
        cancelPending()
        try queue.sync { try file.save(snapshot) }
        pending = nil
    }

    private func cancelPending() {
        generation &+= 1
        delayed?.cancel()
        delayed = nil
    }
}
