import CryptoKit
import Darwin
import Foundation

extension SHA256.Digest {
    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}

/// A skip by name alone does not prove that a queued copy is safe to delete.
struct CopyResult {
    enum Action { case written, identical, skippedByName }
    let destination: MediaFile
    let sha256: String
    let action: Action
    var status: TransferStatus { action == .written ? .imported : .skipped }
}

/// Reads in bounded chunks and publishes only after verification. The input fingerprint
/// comes from the scan, or from the original camera copy when resuming a queue entry.
struct FileTransaction {
    let source: MediaFile
    let stamp: FileStamp
    let expectedDigest: String
    let profile: IngestProfile
    let progress: TransferEngine.ProgressHandler

    func copy(to target: MediaFile, retry: Bool, staging: Bool = false) throws -> CopyResult {
        try source.requireUnchanged(stamp)
        var destination = target
        var replace = false
        if let existing = try target.existing() {
            guard !stamp.sameFile(as: existing), !staging else { throw MediaFolder.unsafePath }
            if retry {
                replace = true
            } else if profile.conflictPolicy == .skip && expectedDigest.isEmpty {
                return CopyResult(destination: target, sha256: "", action: .skippedByName)
            } else {
                if existing.size == stamp.size || profile.conflictPolicy == .skip {
                    let digest = try hashSource()
                    if existing.size == stamp.size, try Self.hash(target) == digest {
                        try target.requireUnchanged(existing)
                        return CopyResult(destination: target, sha256: digest, action: .identical)
                    }
                    if profile.conflictPolicy == .skip {
                        return CopyResult(destination: target, sha256: digest, action: .skippedByName)
                    }
                }
                if profile.conflictPolicy == .rename {
                    destination = try numberedFile(for: target)
                } else {
                    replace = true
                }
            }
        }

        let temporary = MediaFile(folder: destination.folder, name: ".nano-\(UUID().uuidString).partial")
        let output = try temporary.openFile(create: true)
        var published = false
        defer {
            if !published {
                try? output.close()
                _ = unlinkat(temporary.folder.descriptor, temporary.name, 0)
            }
        }
        let hash = try stream(to: output, staging: staging)
        try output.synchronize()
        try output.close()
        // Even if read-back was disabled, deletion of an original needs a verified copy.
        let verification = profile.deleteSourceAfterVerifiedImport && !staging ? .sha256 : profile.verification
        switch verification {
        case .none: break
        case .size:
            guard try temporary.stamp().size == stamp.size else {
                throw NanoIngestError.verificationFailed(String(localized: "文件大小不同"))
            }
        case .sha256:
            try checkDigest(Self.hash(temporary), expected: hash)
        }
        try source.requireUnchanged(stamp)
        try Task.checkCancellation()
        try publish(temporary, as: destination, replace: replace)
        published = true
        return CopyResult(destination: destination, sha256: hash, action: .written)
    }

    private func stream(to output: FileHandle, staging: Bool) throws -> String {
        var completed: Int64 = 0
        var previous: Int64 = -1
        var lastUpdate = -Double.infinity
        func report(force: Bool = false) {
            let now = ProcessInfo.processInfo.systemUptime
            guard completed != previous, force || now - lastUpdate >= 0.2 else { return }
            progress(TransferProgress(profileName: profile.name, filename: source.name,
                                      completedBytes: completed, totalBytes: stamp.size,
                                      profileID: profile.id, writingToQueue: staging))
            lastUpdate = now
            previous = completed
        }

        report()
        let digest = try Self.hash(source) { data in
            try output.write(contentsOf: data)
            completed += Int64(data.count)
            report()
        }
        guard completed == stamp.size else {
            throw NanoIngestError.verificationFailed(String(localized: "文件大小不同"))
        }
        try checkDigest(digest, expected: expectedDigest)
        report(force: true)
        return digest
    }

    private func hashSource() throws -> String {
        let digest = try Self.hash(source)
        try checkDigest(digest, expected: expectedDigest)
        try source.requireUnchanged(stamp)
        return digest
    }

    private func checkDigest(_ digest: String, expected: String) throws {
        if !expected.isEmpty, digest != expected {
            throw NanoIngestError.verificationFailed(String(localized: "SHA-256 不一致"))
        }
    }

    private static func hash(_ file: MediaFile, consume: (Data) throws -> Void = { _ in }) throws -> String {
        let handle = try file.openFile()
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            try Task.checkCancellation()
            let didRead = try autoreleasepool {
                guard let data = try handle.read(upToCount: 4 * 1_024 * 1_024), !data.isEmpty else { return false }
                try consume(data)
                hasher.update(data: data)
                return true
            }
            if !didRead { return hasher.finalize().hexString }
        }
    }

    private func numberedFile(for file: MediaFile) throws -> MediaFile {
        let stem = file.url.deletingPathExtension().lastPathComponent
        let ext = file.url.pathExtension
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        for number in 2...9_999 {
            let next = MediaFile(folder: file.folder, name: "\(stem)_\(number)\(suffix)")
            if try next.existing() == nil { return next }
        }
        return MediaFile(folder: file.folder, name: "\(stem)_\(UUID().uuidString)\(suffix)")
    }

    private func publish(_ temporary: MediaFile, as final: MediaFile, replace: Bool) throws {
        let fd = final.folder.descriptor
        if replace {
            guard renameat(fd, temporary.name, fd, final.name) == 0 else { throw fileError() }
        } else if renameatx_np(fd, temporary.name, fd, final.name, UInt32(RENAME_EXCL)) != 0 {
            // Some network volumes do not implement exclusive rename. A hard link
            // preserves the same no-overwrite guarantee where the volume supports it.
            guard errno == ENOTSUP || errno == EINVAL else { throw fileError() }
            guard linkat(fd, temporary.name, fd, final.name, 0) == 0 else { throw fileError() }
            _ = unlinkat(fd, temporary.name, 0)
        }
    }
}
