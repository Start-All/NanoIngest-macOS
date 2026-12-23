import CryptoKit
import Foundation

private final class TransferStartNotifier: @unchecked Sendable {
    private let lock = NSLock()
    private var gate = OneShotStartGate()
    private let handler: TransferEngine.StartHandler

    init(handler: @escaping TransferEngine.StartHandler) {
        self.handler = handler
    }

    func notify(_ context: TransferStartContext) {
        let shouldNotify = lock.withLock {
            gate.beginIfNeeded()
        }
        if shouldNotify {
            handler(context)
        }
    }
}

public actor TransferEngine {
    public typealias ProgressHandler = @Sendable (TransferProgress) -> Void
    public typealias StartHandler = @Sendable (TransferStartContext) -> Void

    private let fileManager = FileManager.default
    private let database: ImportDatabase

    public init(database: ImportDatabase) {
        self.database = database
    }

    public func matchingProfileIDs(
        for volume: VolumeDescriptor,
        configuration: AppConfiguration
    ) -> Set<UUID> {
        Set(
            configuration.profiles
                .filter { matchesIdentity(profile: $0, volume: volume) }
                .map(\.id)
        )
    }

    public func processVolume(
        _ volume: VolumeDescriptor,
        configuration: AppConfiguration,
        progress: @escaping ProgressHandler,
        onTransferStarted: @escaping StartHandler = { _ in }
    ) async -> [TransferEvent] {
        await database.sessions.perform {
            await self.ingest(volume, configuration: configuration, progress: progress,
                              onTransferStarted: onTransferStarted)
        }
    }

    private func ingest(
        _ volume: VolumeDescriptor,
        configuration: AppConfiguration,
        progress: @escaping ProgressHandler,
        onTransferStarted: @escaping StartHandler
    ) async -> [TransferEvent] {
        guard !volume.isNetwork else { return [] }
        var events: [TransferEvent] = []
        let startNotifier = TransferStartNotifier(handler: onTransferStarted)

        let matchingProfiles = configuration.profiles.filter {
            matchesIdentity(profile: $0, volume: volume)
        }
        if let failure = await database.readError, let profile = matchingProfiles.first {
            return [makeEvent(profile: profile, sourceDeviceName: volume.volumeName,
                              sourcePath: volume.mountURL.path, destinationPath: profile.destination.displayPath,
                              byteCount: 0, status: .failed, message: failure)]
        }
        for profile in matchingProfiles {
            let profileEvents = await processProfile(
                profile,
                volume: volume,
                configuration: configuration,
                startNotifier: startNotifier,
                progress: progress
            )
            events.append(contentsOf: profileEvents)
        }
        return events
    }

    public func flushStaging(
        configuration: AppConfiguration,
        progress: @escaping ProgressHandler,
        onTransferStarted: @escaping StartHandler = { _ in }
    ) async -> [TransferEvent] {
        await database.sessions.perform {
            await self.resumeQueue(configuration: configuration, progress: progress,
                                   onTransferStarted: onTransferStarted)
        }
    }

    private func resumeQueue(
        configuration: AppConfiguration,
        progress: @escaping ProgressHandler,
        onTransferStarted: @escaping StartHandler
    ) async -> [TransferEvent] {
        var events: [TransferEvent] = []
        let startNotifier = TransferStartNotifier(handler: onTransferStarted)
        let enabledProfileIDs = Set(
            configuration.profiles.filter(\.enabled).map(\.id)
        )
        if let failure = await database.readError, let profile = configuration.profiles.first(where: \.enabled) {
            return [makeEvent(profile: profile, sourcePath: configuration.stagingFolder.displayPath,
                              destinationPath: profile.destination.displayPath, byteCount: 0,
                              status: .failed, message: failure)]
        }
        let pending = await database.queue(for: enabledProfileIDs)
        let pendingFileCount = pending.values.reduce(0) { $0 + $1.count }

        for profile in configuration.profiles where profile.enabled {
            guard let stagedRecords = pending[profile.id] else { continue }

            let destinationRoot: URL
            do {
                guard let available = try availableExistingFolder(
                    profile.destination
                ) else {
                    continue
                }
                destinationRoot = available
            } catch {
                for record in stagedRecords {
                    let event = makeEvent(
                        profile: profile,
                        record: record,
                        sourcePath: URL(
                            fileURLWithPath: configuration
                                .stagingFolder.displayPath
                        ).appendingPathComponent(
                            record.stagedRelativePath
                        ).path,
                        destinationPath: profile.destination.displayPath,
                        byteCount: record.sourceByteCount,
                        status: .failed,
                        message: String(localized: "NAS 目标权限或路径错误：\(error.localizedDescription)")
                    )
                    events.append(event)
                }
                continue
            }
            let destinationScoped = destinationRoot.startAccessingSecurityScopedResource()
            defer {
                if destinationScoped {
                    destinationRoot.stopAccessingSecurityScopedResource()
                }
            }

            let stagingRoot: URL
            do {
                guard let available = try availableExistingFolder(
                    configuration.stagingFolder
                ) else {
                    continue
                }
                stagingRoot = available
            } catch {
                for record in stagedRecords {
                    let event = makeEvent(
                        profile: profile,
                        record: record,
                        sourcePath: URL(
                            fileURLWithPath: configuration
                                .stagingFolder.displayPath
                        ).appendingPathComponent(
                            record.stagedRelativePath
                        ).path,
                        destinationPath: profile.destination.displayPath,
                        byteCount: record.sourceByteCount,
                        status: .failed,
                        message: String(localized: "本地待传区权限或路径错误：\(error.localizedDescription)")
                    )
                    events.append(event)
                }
                continue
            }
            let stagingScoped = stagingRoot.startAccessingSecurityScopedResource()
            defer {
                if stagingScoped {
                    stagingRoot.stopAccessingSecurityScopedResource()
                }
            }

            for record in stagedRecords {
                let stagedURL = stagingRoot.appendingPathComponent(record.stagedRelativePath)
                guard fileManager.fileExists(atPath: stagedURL.path) else {
                    let event = makeEvent(
                        profile: profile,
                        record: record,
                        sourcePath: stagedURL.path,
                        destinationPath: destinationRoot
                            .appendingPathComponent(record.destinationRelativePath).path,
                        byteCount: record.sourceByteCount,
                        status: .failed,
                        message: String(localized: "待传记录存在，但本地暂存文件已经不存在")
                    )
                    events.append(event)
                    continue
                }

                startNotifier.notify(TransferStartContext(
                    profileID: profile.id,
                    profileName: profile.name,
                    sourceDeviceName: record.sourceDeviceName,
                    sourcePath: stagedURL.path,
                    filename: stagedURL.lastPathComponent,
                    byteCount: record.sourceByteCount,
                    isRequestedRetry: record.retryRequestedAt != nil,
                    pendingFileCount: pendingFileCount
                ))

                do {
                    let requestedDestination = destinationRoot.appendingPathComponent(
                        record.destinationRelativePath
                    )
                    let outcome = try copyTransactional(
                        source: stagedURL,
                        requestedDestination: requestedDestination,
                        verification: profile.verification,
                        conflictPolicy: profile.conflictPolicy,
                        forceReplace: record.retryRequestedAt != nil,
                        profileName: profile.name,
                        progress: progress
                    )

                    var updated = record
                    updated.status = outcome.wasSkipped ? .skipped : .imported
                    updated.retryRequestedAt = nil
                    updated.contentSHA256 = outcome.sha256
                    updated.destinationIdentity = destinationIdentity(profile.destination)
                    updated.destinationRelativePath = relativePath(
                        of: outcome.destination,
                        from: destinationRoot
                    )
                    updated.updatedAt = Date()
                    try await database.upsert(updated)

                    if outcome.wasSkipped || outcome.wasCopied {
                        try? fileManager.removeItem(at: stagedURL)
                        removeEmptyParents(
                            startingAt: stagedURL.deletingLastPathComponent(),
                            stoppingAt: stagingRoot
                        )
                    }

                    let event = makeEvent(
                        profile: profile,
                        record: record,
                        sourcePath: stagedURL.path,
                        destinationPath: outcome.destination.path,
                        byteCount: record.sourceByteCount,
                        status: outcome.wasSkipped ? .skipped : .imported,
                        message: outcome.wasSkipped
                            ? String(localized: "NAS 中已有该文件，已清理本地暂存副本")
                            : String(localized: "已从本地待传区传输到目标并完成校验")
                    )
                    events.append(event)
                } catch {
                    let event = makeEvent(
                        profile: profile,
                        record: record,
                        sourcePath: stagedURL.path,
                        destinationPath: destinationRoot
                            .appendingPathComponent(record.destinationRelativePath).path,
                        byteCount: record.sourceByteCount,
                        status: .failed,
                        message: error.localizedDescription
                    )
                    events.append(event)
                }
            }
        }
        return events
    }

    private func processProfile(
        _ profile: IngestProfile,
        volume: VolumeDescriptor,
        configuration: AppConfiguration,
        startNotifier: TransferStartNotifier,
        progress: @escaping ProgressHandler
    ) async -> [TransferEvent] {
        var events: [TransferEvent] = []
        let volumeRoot = volume.mountURL.standardizedFileURL
        var sourceRoot = volumeRoot

        var authorizationURL: URL?
        var authorizationScoped = false
        if profile.source.authorizationFolder.isConfigured {
            do {
                let resolved = try profile.source.authorizationFolder.resolvedURL()
                    .standardizedFileURL
                authorizationURL = resolved
                authorizationScoped = resolved.startAccessingSecurityScopedResource()
                try validateAuthorizationRoot(
                    resolved,
                    belongsTo: volumeRoot
                )
                sourceRoot = resolved
            } catch {
                let event = makeEvent(
                    profile: profile,
                    sourceDeviceName: volume.volumeName,
                    sourcePath: volumeRoot.path,
                    destinationPath: profile.destination.displayPath,
                    byteCount: 0,
                    status: .failed,
                    message: String(localized: "Nano 文件夹授权失效：\(error.localizedDescription)")
                )
                return [event]
            }
        }
        defer {
            if authorizationScoped {
                authorizationURL?.stopAccessingSecurityScopedResource()
            }
        }

        let candidates: [CandidateFile]
        do {
            try validateSourceRoot(sourceRoot, matcher: profile.source)
            candidates = try discoverFiles(
                sourceRoot: sourceRoot,
                identityRoot: volumeRoot,
                matcher: profile.source
            )
        } catch {
            let event = makeEvent(
                profile: profile,
                sourceDeviceName: volume.volumeName,
                sourcePath: sourceRoot.path,
                destinationPath: profile.destination.displayPath,
                byteCount: 0,
                status: .failed,
                message: error.localizedDescription
            )
            return [event]
        }
        guard !candidates.isEmpty else { return [] }

        let destinationRoot: URL?
        do {
            destinationRoot = try availableExistingFolder(profile.destination)
        } catch {
            for candidate in candidates {
                let event = makeEvent(
                    profile: profile,
                    sourceDeviceName: volume.volumeName,
                    sourcePath: candidate.url.path,
                    destinationPath: profile.destination.displayPath,
                    byteCount: candidate.byteCount,
                    status: .failed,
                    message: String(localized: "NAS 目标权限或路径错误：\(error.localizedDescription)")
                )
                events.append(event)
            }
            return events
        }
        let destinationScoped = destinationRoot?.startAccessingSecurityScopedResource() ?? false
        defer {
            if destinationScoped {
                destinationRoot?.stopAccessingSecurityScopedResource()
            }
        }

        for candidate in candidates {
            let captureDate = MediaDateReader.bestDate(
                for: candidate.url,
                strategy: profile.dateStrategy
            )
            var candidateIsRequestedRetry = false

            do {
                let folder = try TemplateRenderer.renderFolder(
                    template: profile.folderTemplate,
                    date: captureDate,
                    timeZoneIdentifier: profile.timeZoneIdentifier
                )
                let filename = try TemplateRenderer.renderFilename(
                    template: profile.filenameTemplate,
                    date: captureDate,
                    sourceURL: candidate.url,
                    timeZoneIdentifier: profile.timeZoneIdentifier
                )
                let targetRelative = folder.isEmpty ? filename : "\(folder)/\(filename)"
                let quickKey = makeQuickKey(
                    profile: profile,
                    volume: volume,
                    candidate: candidate,
                    targetRelative: targetRelative
                )

                let existing = await database.record(forQuickKey: quickKey)
                if existing?.suppressesImport == true { continue }
                let isRequestedRetry = existing?.retryRequestedAt != nil
                candidateIsRequestedRetry = isRequestedRetry
                let requestedRelative: String
                if isRequestedRetry,
                   let existing,
                   !existing.destinationRelativePath.isEmpty {
                    requestedRelative = existing.destinationRelativePath
                } else {
                    requestedRelative = targetRelative
                }

                startNotifier.notify(TransferStartContext(
                    profileID: profile.id,
                    profileName: profile.name,
                    sourceDeviceName: volume.volumeName,
                    sourcePath: candidate.url.path,
                    filename: candidate.url.lastPathComponent,
                    byteCount: candidate.byteCount,
                    isRequestedRetry: isRequestedRetry
                ))

                var stagingReason = profile.transferMode == .alwaysStage
                    ? String(localized: "规则设置为总是先暂存")
                    : String(localized: "NAS 尚未连接或目标当前不可用")
                let canDirect = destinationRoot != nil && profile.transferMode != .alwaysStage
                if canDirect, let destinationRoot {
                    do {
                        let outcome = try copyTransactional(
                            source: candidate.url,
                            requestedDestination: destinationRoot
                                .appendingPathComponent(requestedRelative),
                            verification: profile.verification,
                            conflictPolicy: profile.conflictPolicy,
                            forceReplace: isRequestedRetry,
                            profileName: profile.name,
                            progress: progress
                        )

                        let actualRelative = relativePath(
                            of: outcome.destination,
                            from: destinationRoot
                        )
                        let record = ImportLedgerRecord(
                            id: existing?.id ?? UUID(),
                            quickKey: quickKey,
                            profileID: profile.id,
                            sourceDeviceName: volume.volumeName,
                            sourceRelativePath: candidate.relativePath,
                            sourceByteCount: candidate.byteCount,
                            sourceModifiedAt: candidate.modifiedAt,
                            contentSHA256: outcome.sha256,
                            destinationIdentity: destinationIdentity(profile.destination),
                            destinationRelativePath: actualRelative,
                            status: outcome.wasSkipped ? .skipped : .imported,
                            mediaDate: captureDate,
                            mediaTimeZoneIdentifier: profile.timeZoneIdentifier
                        )
                        try await database.upsert(record)

                        var message = outcome.wasSkipped
                            ? String(localized: "目标中已有文件，已按冲突规则跳过")
                            : String(localized: "已传输到目标并完成校验")
                        if !outcome.wasSkipped && profile.deleteSourceAfterVerifiedImport {
                            do {
                                try fileManager.removeItem(at: candidate.url)
                                message += String(localized: "；源文件已按设置删除")
                            } catch {
                                message += String(localized: "；但无法删除源文件：\(error.localizedDescription)")
                            }
                        }

                        let event = makeEvent(
                            profile: profile,
                            sourceDeviceName: volume.volumeName,
                            sourcePath: candidate.url.path,
                            destinationPath: outcome.destination.path,
                            byteCount: candidate.byteCount,
                            status: outcome.wasSkipped ? .skipped : .imported,
                            message: message,
                            mediaDate: captureDate,
                            isRequestedRetry: isRequestedRetry
                        )
                        events.append(event)
                        continue
                    } catch {
                        if profile.transferMode == .directOnly {
                            throw error
                        }
                        stagingReason = String(localized: "NAS 直传失败：\(error.localizedDescription)")
                    }
                }

                guard profile.transferMode != .directOnly else {
                    throw NanoIngestError.destinationUnavailable(
                        profile.destination.displayPath
                    )
                }

                let stagedEvent = try await stage(
                    candidate: candidate,
                    targetRelative: requestedRelative,
                    quickKey: quickKey,
                    existingRecord: existing,
                    profile: profile,
                    sourceDeviceName: volume.volumeName,
                    mediaDate: captureDate,
                    stagingReason: stagingReason,
                    configuration: configuration,
                    progress: progress
                )
                events.append(stagedEvent)
            } catch {
                let event = makeEvent(
                    profile: profile,
                    sourceDeviceName: volume.volumeName,
                    sourcePath: candidate.url.path,
                    destinationPath: profile.destination.displayPath,
                    byteCount: candidate.byteCount,
                    status: .failed,
                    message: error.localizedDescription,
                    mediaDate: captureDate,
                    isRequestedRetry: candidateIsRequestedRetry
                )
                events.append(event)
            }
        }
        return events
    }

    private func stage(
        candidate: CandidateFile,
        targetRelative: String,
        quickKey: String,
        existingRecord: ImportLedgerRecord?,
        profile: IngestProfile,
        sourceDeviceName: String,
        mediaDate: Date,
        stagingReason: String,
        configuration: AppConfiguration,
        progress: @escaping ProgressHandler
    ) async throws -> TransferEvent {
        let currentStagedBytes = await database.stagedByteCount()
        let limitBytes = Int64(configuration.stagingLimitGB) * 1_000_000_000
        guard configuration.stagingLimitGB <= 0
            || currentStagedBytes + candidate.byteCount <= limitBytes else {
            throw NanoIngestError.stagingLimitExceeded
        }

        let stagingRoot = try configuration.stagingFolder.resolvedURL()
        let stagingScoped = stagingRoot.startAccessingSecurityScopedResource()
        defer {
            if stagingScoped {
                stagingRoot.stopAccessingSecurityScopedResource()
            }
        }
        try fileManager.createDirectory(
            at: stagingRoot,
            withIntermediateDirectories: true
        )

        let requested = stagingRoot
            .appendingPathComponent(profile.id.uuidString, isDirectory: true)
            .appendingPathComponent(targetRelative)
        let outcome = try copyTransactional(
            source: candidate.url,
            requestedDestination: requested,
            verification: profile.verification,
            conflictPolicy: profile.conflictPolicy,
            forceReplace: existingRecord?.retryRequestedAt != nil,
            profileName: profile.name,
            progress: progress
        )
        let stagedRelative = relativePath(of: outcome.destination, from: stagingRoot)
        let record = ImportLedgerRecord(
            id: existingRecord?.id ?? UUID(),
            quickKey: quickKey,
            profileID: profile.id,
            sourceDeviceName: sourceDeviceName,
            sourceRelativePath: candidate.relativePath,
            sourceByteCount: candidate.byteCount,
            sourceModifiedAt: candidate.modifiedAt,
            contentSHA256: outcome.sha256,
            destinationIdentity: destinationIdentity(profile.destination),
            destinationRelativePath: targetRelative,
            stagedRelativePath: stagedRelative,
            status: .staged,
            retryRequestedAt: existingRecord?.retryRequestedAt,
            mediaDate: mediaDate,
            mediaTimeZoneIdentifier: profile.timeZoneIdentifier
        )
        try await database.upsert(record)

        let event = makeEvent(
            profile: profile,
            sourceDeviceName: sourceDeviceName,
            sourcePath: candidate.url.path,
            destinationPath: outcome.destination.path,
            byteCount: candidate.byteCount,
            status: .staged,
            message: stagingReason,
            mediaDate: mediaDate,
            isRequestedRetry: existingRecord?.retryRequestedAt != nil
        )
        return event
    }

    private func matchesIdentity(
        profile: IngestProfile,
        volume: VolumeDescriptor
    ) -> Bool {
        guard profile.enabled else { return false }
        let matcher = profile.source

        if !matcher.volumeUUID.isEmpty,
           matcher.volumeUUID.caseInsensitiveCompare(volume.volumeUUID) != .orderedSame {
            return false
        }
        if !matcher.volumeName.isEmpty,
           matcher.volumeName.caseInsensitiveCompare(volume.volumeName) != .orderedSame {
            return false
        }
        if !matcher.deviceVendor.isEmpty,
           !volume.deviceVendor.localizedCaseInsensitiveContains(matcher.deviceVendor) {
            return false
        }
        if !matcher.deviceModel.isEmpty,
           !volume.deviceModel.localizedCaseInsensitiveContains(matcher.deviceModel) {
            return false
        }
        if matcher.requireRemovable, volume.isRemovable == false {
            return false
        }
        if matcher.requireUSB,
           !volume.deviceProtocol.localizedCaseInsensitiveContains("USB") {
            return false
        }

        return true
    }

    private struct CandidateFile {
        let url: URL
        let relativePath: String
        let byteCount: Int64
        let modifiedAt: Date
    }

    private func discoverFiles(
        sourceRoot: URL,
        identityRoot: URL,
        matcher: SourceMatcher
    ) throws -> [CandidateFile] {
        let allowedExtensions = Set(
            matcher.fileExtensions.map {
                $0.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
                    .lowercased()
            }
        )
        var seen = Set<String>()
        var candidates: [CandidateFile] = []
        let resourceKeys: [URLResourceKey] = [
            .isRegularFileKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        for relativeFolder in matcher.relativeFolders {
            guard let folder = safeRelativeURL(relativeFolder, under: sourceRoot) else {
                continue
            }
            var enumerationError: Error?
            guard let enumerator = fileManager.enumerator(
                at: folder,
                includingPropertiesForKeys: resourceKeys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, error in
                    enumerationError = error
                    return false
                }
            ) else {
                throw NanoIngestError.unsupportedSource(
                    String(localized: "无法读取素材目录 \(folder.path)")
                )
            }

            for case let url as URL in enumerator {
                guard allowedExtensions.contains(url.pathExtension.lowercased()),
                      !seen.contains(url.standardizedFileURL.path),
                      let values = try? url.resourceValues(
                        forKeys: Set(resourceKeys)
                      ),
                      values.isRegularFile == true else {
                    continue
                }
                seen.insert(url.standardizedFileURL.path)
                candidates.append(CandidateFile(
                    url: url,
                    relativePath: relativePath(of: url, from: identityRoot),
                    byteCount: Int64(values.fileSize ?? 0),
                    modifiedAt: values.contentModificationDate ?? .distantPast
                ))
            }
            if let enumerationError {
                throw enumerationError
            }
        }
        return candidates.sorted { $0.relativePath < $1.relativePath }
    }

    private func validateAuthorizationRoot(
        _ authorizationRoot: URL,
        belongsTo volumeRoot: URL
    ) throws {
        let authorizationComponents = authorizationRoot.standardizedFileURL.pathComponents
        let volumeComponents = volumeRoot.standardizedFileURL.pathComponents
        if authorizationComponents.starts(with: volumeComponents) {
            return
        }

        let keys: Set<URLResourceKey> = [.volumeUUIDStringKey]
        let authorizationUUID = try? authorizationRoot.resourceValues(
            forKeys: keys
        ).volumeUUIDString
        let volumeUUID = try? volumeRoot.resourceValues(
            forKeys: keys
        ).volumeUUIDString
        if let authorizationUUID,
           let volumeUUID,
           !authorizationUUID.isEmpty,
           authorizationUUID.caseInsensitiveCompare(volumeUUID) == .orderedSame {
            return
        }

        throw NanoIngestError.unsupportedSource(
            String(localized: "已授权的素材位置不属于当前连接的 Nano，请重新选择该设备的 DCIM 文件夹")
        )
    }

    private func validateSourceRoot(
        _ sourceRoot: URL,
        matcher: SourceMatcher
    ) throws {
        do {
            _ = try fileManager.contentsOfDirectory(
                at: sourceRoot,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        } catch {
            throw NanoIngestError.unsupportedSource(
                String(localized: "Nano 已挂载，但读取被拒绝：\(error.localizedDescription)")
            )
        }

        let hasMediaFolder = matcher.relativeFolders.contains { relative in
            guard let folder = safeRelativeURL(relative, under: sourceRoot) else {
                return false
            }
            do {
                return try folder.resourceValues(
                    forKeys: [.isDirectoryKey]
                ).isDirectory == true
            } catch {
                return false
            }
        }
        guard hasMediaFolder else {
            throw NanoIngestError.unsupportedSource(
                String(localized: "没有找到配置的素材目录：\(matcher.relativeFolders.joined(separator: String(localized: "、")))")
            )
        }
    }

    private struct CopyOutcome {
        let destination: URL
        let sha256: String
        let wasCopied: Bool
        let wasSkipped: Bool
    }

    private func copyTransactional(
        source: URL,
        requestedDestination: URL,
        verification: VerificationMode,
        conflictPolicy: ConflictPolicy,
        forceReplace: Bool = false,
        profileName: String,
        progress: @escaping ProgressHandler
    ) throws -> CopyOutcome {
        let parent = requestedDestination.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: parent,
            withIntermediateDirectories: true
        )

        var finalDestination = requestedDestination
        var shouldReplace = false
        if fileManager.fileExists(atPath: finalDestination.path) {
            if forceReplace {
                shouldReplace = true
            } else {
                switch conflictPolicy {
                case .skip:
                    return CopyOutcome(
                        destination: finalDestination,
                        sha256: "",
                        wasCopied: false,
                        wasSkipped: true
                    )
                case .replace:
                    if try filesMatch(source, finalDestination) {
                        return CopyOutcome(
                            destination: finalDestination,
                            sha256: try hashFile(source),
                            wasCopied: false,
                            wasSkipped: true
                        )
                    }
                    shouldReplace = true
                case .rename:
                    if try filesMatch(source, finalDestination) {
                        return CopyOutcome(
                            destination: finalDestination,
                            sha256: try hashFile(source),
                            wasCopied: false,
                            wasSkipped: true
                        )
                    }
                    finalDestination = availableNumberedURL(finalDestination)
                }
            }
        }

        let temporary = parent.appendingPathComponent(
            ".\(finalDestination.lastPathComponent).nanoingest-\(UUID().uuidString).partial"
        )
        guard fileManager.createFile(atPath: temporary.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }

        do {
            let totalBytes = fileSize(source)
            let sourceHandle = try FileHandle(forReadingFrom: source)
            let destinationHandle = try FileHandle(forWritingTo: temporary)
            var hasher = SHA256()
            var completed: Int64 = 0
            var lastReportedBytes: Int64 = -1
            var lastProgressTime = -Double.infinity

            func reportProgress(force: Bool = false) {
                let now = ProcessInfo.processInfo.systemUptime
                guard completed != lastReportedBytes,
                      force || now - lastProgressTime >= 0.2 else {
                    return
                }
                progress(TransferProgress(
                    profileName: profileName,
                    filename: source.lastPathComponent,
                    completedBytes: completed,
                    totalBytes: totalBytes
                ))
                lastReportedBytes = completed
                lastProgressTime = now
            }

            defer {
                try? sourceHandle.close()
                try? destinationHandle.close()
            }

            try forEachFileChunk(from: sourceHandle) { chunk in
                try destinationHandle.write(contentsOf: chunk)
                hasher.update(data: chunk)
                completed += Int64(chunk.count)
                reportProgress()
            }
            reportProgress(force: true)
            try destinationHandle.synchronize()

            let sourceHash = hasher.finalize().hexString
            switch verification {
            case .none:
                break
            case .size:
                guard fileSize(source) == fileSize(temporary) else {
                    throw NanoIngestError.verificationFailed(String(localized: "文件大小不同"))
                }
            case .sha256:
                guard sourceHash == (try hashFile(temporary)) else {
                    throw NanoIngestError.verificationFailed(String(localized: "SHA-256 不一致"))
                }
            }

            if shouldReplace {
                _ = try fileManager.replaceItemAt(
                    finalDestination,
                    withItemAt: temporary,
                    backupItemName: nil,
                    options: []
                )
            } else {
                try fileManager.moveItem(at: temporary, to: finalDestination)
            }

            return CopyOutcome(
                destination: finalDestination,
                sha256: sourceHash,
                wasCopied: true,
                wasSkipped: false
            )
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    private func filesMatch(_ first: URL, _ second: URL) throws -> Bool {
        guard fileSize(first) == fileSize(second) else { return false }
        return try hashFile(first) == hashFile(second)
    }

    private func hashFile(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        try forEachFileChunk(from: handle) { chunk in
            hasher.update(data: chunk)
        }
        return hasher.finalize().hexString
    }

    private func forEachFileChunk(
        from handle: FileHandle,
        body: (Data) throws -> Void
    ) throws {
        let chunkSize = 4 * 1_024 * 1_024
        while true {
            let didReadChunk = try autoreleasepool { () throws -> Bool in
                guard let chunk = try handle.read(upToCount: chunkSize),
                      !chunk.isEmpty else {
                    return false
                }
                try body(chunk)
                return true
            }
            guard didReadChunk else { return }
        }
    }

    private func fileSize(_ url: URL) -> Int64 {
        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    private func availableNumberedURL(_ original: URL) -> URL {
        let parent = original.deletingLastPathComponent()
        let stem = original.deletingPathExtension().lastPathComponent
        let pathExtension = original.pathExtension

        for index in 2...9_999 {
            let suffix = pathExtension.isEmpty ? "" : ".\(pathExtension)"
            let candidate = parent.appendingPathComponent("\(stem)_\(index)\(suffix)")
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return parent.appendingPathComponent(
            "\(stem)_\(UUID().uuidString).\(pathExtension)"
        )
    }

    private func availableExistingFolder(
        _ reference: FolderReference
    ) throws -> URL? {
        guard reference.isConfigured else {
            throw NanoIngestError.missingConfiguration(String(localized: "尚未选择目标文件夹"))
        }
        let url = try reference.resolvedURL()
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return nil
        }
        guard isDirectory.boolValue else {
            throw NanoIngestError.destinationUnavailable(
                String(localized: "\(url.path) 不是文件夹")
            )
        }
        let values = try url.resourceValues(
            forKeys: [.isDirectoryKey, .isWritableKey]
        )
        guard values.isDirectory == true,
              values.isWritable == true,
              fileManager.isWritableFile(atPath: url.path) else {
            throw NanoIngestError.destinationUnavailable(
                String(localized: "\(url.path) 存在，但 NanoIngest 没有写入权限")
            )
        }
        return url
    }

    private func safeRelativeURL(_ relative: String, under root: URL) -> URL? {
        let normalized = relative
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        guard !normalized.contains("..") else { return nil }

        let candidate = normalized.reduce(root) {
            $0.appendingPathComponent($1)
        }.standardizedFileURL
        guard candidate.path == root.standardizedFileURL.path
            || candidate.path.hasPrefix(root.standardizedFileURL.path + "/") else {
            return nil
        }
        return candidate
    }

    private func relativePath(of url: URL, from root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath) else { return url.lastPathComponent }
        return String(path.dropFirst(rootPath.count))
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func destinationIdentity(_ reference: FolderReference) -> String {
        NSString(string: reference.displayPath).expandingTildeInPath
    }

    private func makeQuickKey(
        profile: IngestProfile,
        volume: VolumeDescriptor,
        candidate: CandidateFile,
        targetRelative: String
    ) -> String {
        let raw = [
            profile.id.uuidString,
            volume.volumeUUID.isEmpty ? volume.volumeName : volume.volumeUUID,
            candidate.relativePath,
            String(candidate.byteCount),
            String(Int64(candidate.modifiedAt.timeIntervalSince1970)),
            destinationIdentity(profile.destination),
            targetRelative
        ].joined(separator: "\u{001F}")
        return SHA256.hash(data: Data(raw.utf8)).hexString
    }

    private func makeEvent(
        profile: IngestProfile,
        sourceDeviceName: String = "",
        sourcePath: String,
        destinationPath: String,
        byteCount: Int64,
        status: TransferStatus,
        message: String,
        mediaDate: Date? = nil,
        isRequestedRetry: Bool = false
    ) -> TransferEvent {
        TransferEvent(
            profileID: profile.id,
            profileName: profile.name,
            sourceDeviceName: sourceDeviceName,
            sourcePath: sourcePath,
            destinationPath: destinationPath,
            byteCount: byteCount,
            status: status,
            message: message,
            mediaDate: mediaDate,
            mediaTimeZoneIdentifier: profile.timeZoneIdentifier,
            isRequestedRetry: isRequestedRetry
        )
    }

    private func makeEvent(
        profile: IngestProfile,
        record: ImportLedgerRecord,
        sourcePath: String,
        destinationPath: String,
        byteCount: Int64,
        status: TransferStatus,
        message: String
    ) -> TransferEvent {
        TransferEvent(
            profileID: profile.id,
            profileName: profile.name,
            sourceDeviceName: record.sourceDeviceName,
            sourcePath: sourcePath,
            destinationPath: destinationPath,
            byteCount: byteCount,
            status: status,
            message: message,
            mediaDate: record.mediaDate,
            mediaTimeZoneIdentifier: record.mediaTimeZoneIdentifier,
            isRequestedRetry: record.retryRequestedAt != nil
        )
    }

    private func removeEmptyParents(startingAt url: URL, stoppingAt root: URL) {
        var current = url.standardizedFileURL
        let stopPath = root.standardizedFileURL.path
        while current.path != stopPath,
              current.path.hasPrefix(stopPath + "/") {
            guard let contents = try? fileManager.contentsOfDirectory(
                at: current,
                includingPropertiesForKeys: nil
            ), contents.isEmpty else {
                return
            }
            try? fileManager.removeItem(at: current)
            current.deleteLastPathComponent()
        }
    }
}

private extension SHA256.Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
