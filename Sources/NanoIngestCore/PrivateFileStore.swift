import Darwin
import Foundation

/// Writes app-owned data in the same directory as its destination. The temporary file
/// is private from the moment it is created, including when the payload is a settings export.
public enum PrivateFileStore {
    public static func replace(_ data: Data, at url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let folder = try MediaFolder(directory)
        let temporary = MediaFile(folder: folder, name: ".nano-\(UUID().uuidString).tmp")
        let handle = try temporary.openFile(create: true)
        let created = try FileStamp(handle)
        var committed = false
        defer {
            if !committed {
                try? handle.close()
                if let file = try? temporary.stamp(), file.sameFile(as: created) {
                    try? temporary.remove(ifUnchanged: file)
                }
            }
        }
        try handle.write(contentsOf: data)
        try handle.synchronize()
        let written = try FileStamp(handle)
        try handle.close()
        guard folder.isCurrentRoot(), written.size == data.count else { throw CocoaError(.fileWriteUnknown) }
        try temporary.requireDestination(written)
        let name = url.lastPathComponent
        guard !name.isEmpty, !name.contains("/"), !name.contains("\0") else { throw CocoaError(.fileWriteInvalidFileName) }
        guard renameat(folder.descriptor, temporary.name, folder.descriptor, name) == 0 else { throw fileError() }
        committed = true
    }
}
