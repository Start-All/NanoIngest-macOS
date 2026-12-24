import Darwin
import Foundation

public extension FolderReference {
    /// Passive checks use only the chosen directory and never create a file or mount a share.
    func readableSource(folders: [String]) throws -> Bool {
        let root = try MediaFolder(resolvedURL())
        var found = false
        for path in folders {
            do {
                let normalized = path.replacingOccurrences(of: "\\", with: "/")
                _ = try normalized == "." || normalized.isEmpty ? root : root.directory(normalized)
                found = true
            } catch POSIXError.ENOENT { continue }
        }
        return found
    }

    /// Resolve a receipt beneath a selected folder. Reject missing files,
    /// symlinks and traversal using the same rules as the import engine.
    func existingFileURL(relativePath: String) throws -> URL {
        let directory = try MediaFolder(resolvedURL())
        let file = try directory.file(relativePath)
        _ = try file.stamp()
        return file.url
    }

    func writableDestination() throws -> Bool { try MediaFolder.destination(self) != nil }

    /// Called only from an explicit picker or write test. The temporary inode is
    /// created exclusively and is removed only if it still matches the open file.
    func testWrite(createQueue: Bool) throws {
        let folder = try MediaFolder(resolvedURL(), createQueue: createQueue)
        let file = MediaFile(folder: folder, name: ".nano-test-\(UUID().uuidString)")
        let output = try file.openFile(create: true)
        func removeTestFile() throws {
            var info = stat()
            guard fstat(output.fileDescriptor, &info) == 0 else { throw fileError() }
            try file.remove(ifUnchanged: FileStamp(info))
        }
        defer { try? output.close() }
        do {
            try output.write(contentsOf: Data([0]))
            try output.synchronize()
        } catch {
            try? removeTestFile()
            throw error
        }
        try removeTestFile()
    }

    var refreshedIfStale: FolderReference {
        guard bookmarkData != nil, let resolution = try? resolve(), resolution.isStale else { return self }
        let scoped = resolution.url.startAccessingSecurityScopedResource()
        defer { if scoped { resolution.url.stopAccessingSecurityScopedResource() } }
        return (try? Self.make(from: resolution.url)) ?? self
    }
}

public extension Error {
    var folderUnavailable: Bool { meansUnavailable }
}
