import Foundation

/// Public entry points share an exclusive session with ledger edits and resets.
public actor TransferEngine {
    public typealias ProgressHandler = @Sendable (TransferProgress) -> Void
    public typealias ReceiptHandler = @Sendable (ImportLedgerRecord) -> Void
    public typealias StartHandler = @Sendable (TransferStartContext) -> Void

    private let database: ImportDatabase

    public init(database: ImportDatabase) { self.database = database }

    public func matchingProfileIDs(for volume: VolumeDescriptor, configuration: AppConfiguration) -> Set<UUID> {
        Set(configuration.profiles.filter { $0.matches(volume) }.map(\.id))
    }

    public func processVolume(_ volume: VolumeDescriptor, configuration: AppConfiguration,
                              onRecordStored: @escaping ReceiptHandler = { _ in },
                              progress: @escaping ProgressHandler,
                              onTransferStarted: @escaping StartHandler = { _ in }) async -> [TransferEvent] {
        await database.sessions.perform { [database] in
            var session = TransferSession(database: database, configuration: configuration,
                                          progress: progress, started: onTransferStarted, stored: onRecordStored)
            return await session.ingest(volume)
        }
    }

    public func flushStaging(configuration: AppConfiguration, onRecordStored: @escaping ReceiptHandler = { _ in },
                             progress: @escaping ProgressHandler,
                             onTransferStarted: @escaping StartHandler = { _ in }) async -> [TransferEvent] {
        await database.sessions.perform { [database] in
            var session = TransferSession(database: database, configuration: configuration,
                                          progress: progress, started: onTransferStarted, stored: onRecordStored)
            return await session.resume()
        }
    }
}

/// One value per pass. No mutable state or locks are shared between passes.
private struct TransferSession {
    let database: ImportDatabase
    let configuration: AppConfiguration
    let progress: TransferEngine.ProgressHandler
    let started: TransferEngine.StartHandler
    let stored: TransferEngine.ReceiptHandler
    var gate = OneShotStartGate()
    var events = [TransferEvent]()
    var cleanup = SourceCleanup()

    mutating func ingest(_ volume: VolumeDescriptor) async -> [TransferEvent] {
        let profiles = configuration.profiles.filter { $0.matches(volume) }
        guard let first = profiles.first else { return [] }
        if let failure = await database.readError {
            return [first.event(from: volume.mountURL.path, device: volume.volumeName, message: failure)]
        }
        for profile in profiles {
            if Task.isCancelled { return events }
            do {
                let scanner = try MediaScanner(volume: volume, matcher: profile.source)
                let clips = try scanner.clips()
                guard !clips.isEmpty else { continue }
                guard profile.destination.isConfigured else {
                    throw NanoIngestError.missingConfiguration(String(localized: "尚未选择目标文件夹"))
                }
                let target = try profile.transferMode == .alwaysStage ? nil : MediaFolder.destination(profile.destination)
                // The folder template can enter the camera even when the
                // selected destination itself is outside the mount.
                let destination = target?.url ?? URL(fileURLWithPath: profile.destination.identity, isDirectory: true)
                let boundary = try CameraBoundary(destination, volume: volume)
                for clip in clips {
                    if Task.isCancelled { return events }
                    await ingest(clip, scanner: scanner, profile: profile, volume: volume,
                                 target: target, boundary: boundary)
                }
            } catch {
                cleanup.incompleteScan = true
                events.append(profile.event(from: volume.mountURL.path, device: volume.volumeName,
                                            message: error.localizedDescription))
            }
        }
        cleanup.apply(to: &events)
        return events
    }

    private mutating func ingest(_ clip: CameraClip, scanner: MediaScanner, profile: IngestProfile,
                                 volume: VolumeDescriptor, target: MediaFolder?, boundary: CameraBoundary) async {
        var current: ImportLedgerRecord?
        do {
            guard let plan = try await ImportPlan.camera(clip, in: scanner.root, volume: volume,
                                                        profile: profile, database: database) else {
                cleanup.protect(clip)
                return
            }
            current = plan.record
            try boundary.validate(plan.record.destinationRelativePath)
            if gate.beginIfNeeded() { started(plan.startContext(pending: 0)) }
            var reason = profile.transferMode == .alwaysStage
                ? String(localized: "规则设置为总是先暂存")
                : String(localized: "NAS 尚未连接或目标当前不可用")
            var copied: CopyResult?
            if let target {
                do {
                    copied = try plan.copy(into: target, progress: progress)
                } catch {
                    guard profile.transferMode == .directWithStaging, error.canStage else { throw error }
                    reason = String(localized: "NAS 直传失败：\(error.localizedDescription)")
                }
            }
            if let copied, let target {
                // A failed ledger write is not a NAS outage. Never stage a second copy here.
                let row = plan.finalRecord(copied)
                try await database.storeInSession(row)
                stored(row)
                let message = copied.status == .skipped
                    ? String(localized: "目标中已有文件，已按冲突规则跳过")
                    : String(localized: "已传输到目标")
                events.append(plan.event(copied, message: message))
                cleanup.consider(clip, plan: plan, source: scanner.root, target: target, row: row,
                                 result: copied, eventIndex: events.count - 1)
            } else {
                cleanup.protect(clip)
                guard profile.transferMode != .directOnly else {
                    throw NanoIngestError.destinationUnavailable(profile.destination.displayPath)
                }
                let event = try await stage(plan, volume: volume, reason: reason)
                events.append(event)
            }
        } catch {
            cleanup.protect(clip)
            events.append(profile.event(from: clip.url.path, record: current, device: volume.volumeName,
                                        bytes: clip.byteCount, message: error.localizedDescription))
        }
    }

    private func stage(_ plan: ImportPlan, volume: VolumeDescriptor, reason: String) async throws -> TransferEvent {
        let used = await database.stagedByteCount()
        let (sum, overflow) = used.addingReportingOverflow(plan.stamp.size)
        let limit = Int64(clamping: configuration.stagingLimitGB)
        guard !overflow, limit <= 0 || limit > Int64.max / 1_000_000_000 || sum <= limit * 1_000_000_000 else {
            throw NanoIngestError.stagingLimitExceeded
        }
        let url = try configuration.stagingFolder.resolvedURL()
        let boundary = try CameraBoundary(url, volume: volume)
        let queue = try MediaFolder(url, createQueue: true)
        // Conflict policies apply at the destination. Every pending transfer needs its own file.
        var record = plan.record
        let path = "\(record.profileID.uuidString)/\(UUID().uuidString)/\(record.destinationRelativePath)"
        try boundary.validate(path)
        let copy = try plan.copy(into: queue, queuePath: path, progress: progress)
        record.status = .staged
        record.stagedRelativePath = path
        record.contentSHA256 = copy.sha256
        record.copyCheck = copy.check
        record.updatedAt = Date()
        do {
            try await database.storeInSession(record)
            stored(record)
        } catch {
            // This private slot was just created. The original is still on the camera.
            try? copy.destination.remove(ifUnchanged: copy.destinationStamp)
            copy.destination.folder.trimEmptyDirectories()
            throw error
        }
        return plan.event(copy, status: .staged, message: reason)
    }

    mutating func resume() async -> [TransferEvent] {
        let profiles = configuration.profiles.filter(\.enabled)
        guard let first = profiles.first else { return [] }
        if let failure = await database.readError {
            return [first.event(from: configuration.stagingFolder.displayPath, message: failure)]
        }
        let groups = await database.queue(for: Set(profiles.map(\.id)))
        let pending = groups.values.reduce(0) { $0 + $1.count }
        for profile in profiles {
            guard let records = groups[profile.id] else { continue }
            do {
                guard let destination = try MediaFolder.destination(profile.destination) else { continue }
                let location = try configuration.stagingFolder.resolvedURL()
                let queue = try MediaFolder(location)
                for record in records {
                    if Task.isCancelled { return events }
                    await resume(record, from: queue, into: destination, profile: profile, pending: pending)
                }
            } catch {
                for record in records {
                    let source = record.queueDisplayPath(in: configuration.stagingFolder.displayPath)
                    events.append(profile.event(from: source, record: record, message: error.localizedDescription))
                }
            }
        }
        return events
    }

    private mutating func resume(_ record: ImportLedgerRecord, from queue: MediaFolder,
                                 into target: MediaFolder, profile: IngestProfile, pending: Int) async {
        var prepared = false
        do {
            let plan = try ImportPlan.queued(record, in: queue, profile: profile)
            prepared = true
            if gate.beginIfNeeded() { started(plan.startContext(pending: pending)) }
            let copy = try plan.copy(into: target, progress: progress)
            let row = plan.finalRecord(copy)
            try await database.storeInSession(row)
            var message = copy.status == .skipped
                ? String(localized: "目标中已有相同文件")
                : String(localized: "已从本地待传区传输到目标")
            if copy.action == .skippedByName {
                message = String(localized: "已按文件名跳过，未确认内容相同，暂存副本已保留")
            } else {
                // The ledger write can suspend. If the published copy disappears
                // in that interval, keep this job linked to its original queue file.
                do {
                    guard target.isCurrentRoot(), queue.isCurrentRoot() else { throw MediaFile.changedDestination }
                    let published = try target.file(row.destinationRelativePath)
                    try published.requireDestination(copy.destinationStamp)
                } catch {
                    try await database.storeInSession(record)
                    throw MediaFile.changedDestination
                }
                do {
                    try plan.input.remove(ifUnchanged: plan.stamp)
                    plan.input.folder.trimEmptyDirectories()
                } catch {
                    message += String(localized: "；未能清理暂存副本：\(error.localizedDescription)")
                }
            }
            // A reverted delivery must never advance the live counters or temporarily
            // remove a pending job from the UI.
            stored(row)
            events.append(plan.event(copy, message: message))
        } catch {
            let source = record.queueDisplayPath(in: queue.url.path)
            let message = error.meansUnavailable && !prepared
                ? String(localized: "待传记录存在，但本地暂存文件已经不存在") : error.localizedDescription
            events.append(profile.event(from: source, record: record, message: message))
        }
    }
}

private extension ImportLedgerRecord {
    /// A preflight failure has no ImportPlan. Identify the affected clip in
    /// the log without opening a file or trusting an unsafe ledger path.
    func queueDisplayPath(in root: String) -> String {
        guard (try? MediaFolder.components(stagedRelativePath)) != nil else { return root }
        return (root as NSString).appendingPathComponent(stagedRelativePath)
    }
}

private extension Error {
    var canStage: Bool {
        if self is CancellationError || self is NanoIngestError { return false }
        if let error = self as? POSIXError, [.ELOOP, .ENOTDIR].contains(error.code) { return false }
        return true
    }
}

/// Validate both the base folder and the rendered route before writing.
private struct CameraBoundary {
    private let destination: URL
    private let mount: [String]
    private let depth: Int?

    init(_ destination: URL, volume: VolumeDescriptor) throws {
        self.destination = destination
        mount = volume.mountURL.resolvingSymlinksInPath().pathComponents
        // Foundation may leave every component unresolved if the last
        // folder doesn't exist yet. Resolve the existing parent first so
        // a queue behind an alias cannot be created on the camera.
        var ancestor = destination
        var missing = [String]()
        while ancestor.pathComponents.count > 1 && !FileManager.default.fileExists(atPath: ancestor.path) {
            missing.append(ancestor.lastPathComponent)
            ancestor.deleteLastPathComponent()
        }
        let base = ancestor.resolvingSymlinksInPath().pathComponents + missing.reversed()
        guard !base.starts(with: mount) else { throw Self.overlap }
        depth = mount.starts(with: base) ? mount.count - base.count : nil
    }

    func validate(_ path: String) throws {
        guard let depth else { return }
        let parents = try MediaFolder.components(path).dropLast()
        guard parents.count >= depth else { return }
        let candidate = parents.prefix(depth).reduce(destination) {
            $0.appendingPathComponent($1, isDirectory: true)
        }
        guard candidate.resolvingSymlinksInPath().pathComponents != mount else { throw Self.overlap }
    }

    private static var overlap: NanoIngestError {
        .destinationUnavailable(String(localized: "目标或暂存位置不能在源设备内"))
    }
}
