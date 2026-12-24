import Foundation
import NanoIngestCore

/// All automatic work is driven by a mount, wake, network change or explicit
/// command. The queue can drain without a camera. Nothing runs on an idle timer.
@MainActor
final class ImportCoordinator {
    enum Change {
        case busy(Bool)
        case checking(VolumeDescriptor, [IngestProfile])
        case checkingQueue
        case started(TransferStartContext, resuming: Bool)
        case progress(TransferProgress, uptime: TimeInterval)
        case stored(ImportLedgerRecord)
        case finished([TransferEvent], resuming: Bool, manual: Bool)
        case countdown(VolumeDescriptor?)
        case eject(VolumeDescriptor, idle: Bool)
    }

    fileprivate enum Work {
        case camera(VolumeDescriptor, manual: Bool)
        case queue
    }
    private enum Callback {
        case start(TransferStartContext)
        case progress(TransferProgress, uptime: TimeInterval)
        case stored(ImportLedgerRecord)
    }

    private let engine: TransferEngine
    private let database: ImportDatabase
    private let idleDelay: Duration
    private let emit: (Change) -> Void
    private var configuration: AppConfiguration
    private var mounted: [String: VolumeDescriptor] = [:]
    private var jobs: [Work] = []
    private var worker: Task<Void, Never>?
    private var transfer: Task<[TransferEvent], Never>?
    private var activeDevice: String?
    private var manualResume = false
    private var revision: UInt = 0
    private var countdown: Task<Void, Never>?
    private var idleCandidate: (camera: VolumeDescriptor, profiles: [IngestProfile])?

    init(database: ImportDatabase, configuration: AppConfiguration, idleDelay: Duration = .seconds(10),
         emit: @escaping (Change) -> Void) {
        self.database = database
        self.engine = TransferEngine(database: database)
        self.configuration = configuration
        self.idleDelay = idleDelay
        self.emit = emit
    }

    func configure(_ value: AppConfiguration) {
        guard configuration != value else { return }
        if configuration.profiles != value.profiles || configuration.stagingFolder != value.stagingFolder
            || configuration.stagingLimitGB != value.stagingLimitGB || configuration.importOnConnect != value.importOnConnect {
            if !value.importOnConnect {
                jobs.removeAll { if case .camera(_, false) = $0 { return true }; return false }
            }
            revision &+= 1
            cancelCountdown()
        }
        configuration = value
    }

    func mounted(_ volume: VolumeDescriptor, manual: Bool = false) {
        let key = volume.id
        if let previous = mounted[key], previous != volume { unmounted(previous.mountURL) }
        mounted[key] = volume
        if idleCandidate?.camera.id == key { cancelCountdown() }
        guard configuration.importOnConnect || manual, !readyProfiles(for: volume).isEmpty else {
            resume()
            return
        }
        guard activeDevice != key || transfer?.isCancelled == true else { return }
        if let queued = jobs.firstIndex(where: { $0.device == key }) {
            // An explicit request must survive a later pause of automatic imports.
            if manual { jobs[queued] = .camera(volume, manual: true) }
            return
        }
        jobs.append(.camera(volume, manual: manual))
        startWorker()
    }

    func unmounted(_ url: URL) {
        let key = url.standardizedFileURL.path
        mounted.removeValue(forKey: key)
        jobs.removeAll { $0.device == key }
        if activeDevice == key { transfer?.cancel() }
        if idleCandidate?.camera.id == key { cancelCountdown() }
    }

    func resume(manual: Bool = false) {
        if manual { cancelCountdown() }
        manualResume = manualResume || manual
        guard !jobs.contains(where: { $0.device == nil }) else { return }
        jobs.append(.queue)
        startWorker()
    }

    func cancelCountdown() {
        idleCandidate = nil
        guard countdown != nil else { return }
        countdown?.cancel()
        countdown = nil
        emit(.countdown(nil))
    }

    func stop() {
        revision &+= 1
        cancelCountdown()
        mounted.removeAll()
        jobs.removeAll()
        manualResume = false
        transfer?.cancel()
        worker?.cancel()
    }

    var hasPendingWork: Bool { worker != nil }

    func waitForWork() async {
        // A cancelled worker can hand new mount events to its replacement.
        while let worker { await worker.value }
    }

    private func readyProfiles(for volume: VolumeDescriptor) -> [IngestProfile] {
        configuration.profiles.filter {
            $0.matches(volume) && $0.source.authorizationFolder.isConfigured && $0.destination.isConfigured
        }
    }

    private func startWorker() {
        guard worker == nil else { return }
        worker = Task { [weak self] in await self?.processPending() }
    }

    private func processPending() async {
        var busy = false
        defer {
            worker = nil
            if busy { emit(.busy(false)) }
            if !jobs.isEmpty { startWorker() }
            else if !Task.isCancelled { startIdleCountdownIfNeeded() }
        }
        while !jobs.isEmpty && !Task.isCancelled {
            let work = jobs.removeFirst()
            var snapshot = configuration
            let currentRevision = revision
            let manual: Bool
            let camera: VolumeDescriptor?
            switch work {
            case .camera(let volume, let explicit):
                guard snapshot.importOnConnect || explicit else { continue }
                let profiles = readyProfiles(for: volume)
                guard mounted[volume.id] == volume, !profiles.isEmpty else { continue }
                snapshot.profiles = profiles
                activeDevice = volume.id
                manual = explicit
                camera = volume
                cancelCountdown()
                emit(.checking(volume, profiles))
            case .queue:
                manual = manualResume
                manualResume = false
                camera = nil
                let ids = Set(snapshot.profiles.filter(\.enabled).map(\.id))
                let count = await database.stagedRecordCount(profileIDs: ids)
                guard !Task.isCancelled else { return }
                guard currentRevision == revision else { resume(manual: manual); continue }
                guard count > 0 else {
                    if manual { emit(.finished([], resuming: true, manual: true)) }
                    continue
                }
                emit(.checkingQueue)
            }
            if !busy { busy = true; emit(.busy(true)) }
            let events = await run(camera, snapshot: snapshot)
            let cancelled = transfer?.isCancelled == true
            activeDevice = nil
            transfer = nil
            guard !Task.isCancelled else { return }
            // A rejected queue item can fail before the engine sends a start callback.
            if camera == nil && !events.isEmpty { cancelCountdown() }
            emit(.finished(events, resuming: camera == nil, manual: manual))
            if let camera {
                resume()
                guard !cancelled, revision == currentRevision, mounted[camera.id] == camera else { continue }
                considerEject(camera, profiles: snapshot.profiles, events: events)
            }
        }
    }

    /// Deliver progress and start notices in the order the engine emitted them.
    /// Drain the stream before announcing completion, even for a one-byte clip.
    private func run(_ camera: VolumeDescriptor?, snapshot: AppConfiguration) async -> [TransferEvent] {
        let (stream, continuation) = AsyncStream<Callback>.makeStream()
        let task = Task { [engine] in
            defer { continuation.finish() }
            let progress: TransferEngine.ProgressHandler = {
                continuation.yield(.progress($0, uptime: ProcessInfo.processInfo.systemUptime))
            }
            let receipt: TransferEngine.ReceiptHandler = { continuation.yield(.stored($0)) }
            let start: TransferEngine.StartHandler = { continuation.yield(.start($0)) }
            if let camera {
                var events = await engine.processVolume(camera, configuration: snapshot, onRecordStored: receipt,
                                                       progress: progress, onTransferStarted: start)
                // A detach between files or while waiting for the ledger leaves
                // no per-file failure. Never report that pass as empty or complete.
                if Task.isCancelled, !events.contains(where: { $0.status == .failed }),
                   let profile = snapshot.profiles.first {
                    events.append(TransferEvent(profileID: profile.id, profileName: profile.name,
                                                sourceDeviceName: camera.volumeName, sourcePath: camera.mountURL.path,
                                                destinationPath: "", byteCount: 0, status: .failed,
                                                message: String(localized: "相机已断开，导入中断。请重新连接后检查剩余文件。")))
                }
                return events
            }
            return await engine.flushStaging(configuration: snapshot, onRecordStored: receipt,
                                             progress: progress, onTransferStarted: start)
        }
        transfer = task
        for await signal in stream {
            switch signal {
            case .start(let context):
                if camera == nil { cancelCountdown() }
                emit(.started(context, resuming: camera == nil))
            case .progress(let sample, let uptime): emit(.progress(sample, uptime: uptime))
            case .stored(let record): emit(.stored(record))
            }
        }
        return await task.value
    }

    private func considerEject(_ camera: VolumeDescriptor, profiles: [IngestProfile], events: [TransferEvent]) {
        guard !profiles.isEmpty, configuration.profiles.filter({ $0.matches(camera) }) == profiles,
              !events.contains(where: { $0.status == .failed || $0.sourceRemoval == .failed }) else { return }
        if !events.isEmpty {
            let allowed = Set(profiles.filter(\.autoEject).map(\.id))
            if events.contains(where: { allowed.contains($0.profileID) }) {
                emit(.eject(camera, idle: false))
            }
            return
        }

        guard profiles.allSatisfy(\.autoEjectWhenNoMedia) else { return }
        // An empty camera scan also schedules a queue check. Give the user a
        // full countdown only once that check has finished without a transfer.
        idleCandidate = (camera, profiles)
    }

    private func startIdleCountdownIfNeeded() {
        guard countdown == nil, let (camera, profiles) = idleCandidate else { return }
        countdown = Task { [weak self, idleDelay] in
            do { try await Task.sleep(for: idleDelay) } catch { return }
            // A new network event can start another check during the delay.
            await self?.waitForWork()
            guard let self, !Task.isCancelled, self.mounted[camera.id] == camera,
                  self.readyProfiles(for: camera) == profiles else { return }
            self.countdown = nil
            self.idleCandidate = nil
            self.emit(.countdown(nil))
            self.emit(.eject(camera, idle: true))
        }
        emit(.countdown(camera))
    }
}

private extension ImportCoordinator.Work {
    var device: String? {
        if case .camera(let camera, _) = self { return camera.id }
        return nil
    }
}
