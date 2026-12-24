import Darwin
import Foundation

extension Error {
    var meansUnavailable: Bool {
        let failure = self as NSError
        if failure.domain == NSCocoaErrorDomain {
            return [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code)
        }
        guard failure.domain == NSPOSIXErrorDomain else { return false }
        return [ENOENT, ENXIO, ENODEV, ENETDOWN, ENETUNREACH, ENOTCONN, EHOSTUNREACH]
            .contains(Int32(failure.code))
    }
}

func fileError(_ code: Int32 = errno) -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
}

/// An open folder anchors all subsequent operations, even if the path disappears
/// when a share disconnects. Descendants never follow symbolic links.
final class MediaFolder {
    let url: URL
    let descriptor: Int32
    private let parent: MediaFolder?
    private let scoped: Bool

    init(_ url: URL, createQueue: Bool = false) throws {
        guard url.isFileURL, url.path.hasPrefix("/"), !url.path.contains("\0") else {
            throw Self.unsafePath
        }
        self.url = url
        parent = nil
        scoped = url.startAccessingSecurityScopedResource()
        do {
            // Only a local queue may be created. Never recreate an offline mount point.
            if createQueue && !url.pathComponents.starts(with: ["/", "Volumes"]) {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])
            }
            descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
            guard descriptor >= 0 else { throw fileError() }
        } catch {
            if scoped { url.stopAccessingSecurityScopedResource() }
            throw error
        }
    }

    private init(parent: MediaFolder, name: String, create: Bool) throws {
        self.parent = parent
        scoped = false
        url = parent.url.appendingPathComponent(name, isDirectory: true)
        let fd = parent.descriptor
        let flags = O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW
        var opened = openat(fd, name, flags)
        if opened < 0, errno == ENOENT, create {
            guard mkdirat(fd, name, 0o755) == 0 || errno == EEXIST else { throw fileError() }
            opened = openat(fd, name, flags)
        }
        guard opened >= 0 else { throw fileError() }
        descriptor = opened
    }

    deinit {
        close(descriptor)
        if scoped { url.stopAccessingSecurityScopedResource() }
    }

    static func destination(_ reference: FolderReference) throws -> MediaFolder? {
        guard reference.isConfigured else {
            throw NanoIngestError.missingConfiguration(String(localized: "尚未选择目标文件夹"))
        }
        do {
            let folder = try MediaFolder(reference.resolvedURL())
            guard reference.identifies(folder.url) else {
                throw NanoIngestError.destinationUnavailable(reference.displayPath)
            }
            if faccessat(folder.descriptor, ".", W_OK, 0) != 0 {
                throw NanoIngestError.destinationUnavailable(
                    String(localized: "\(folder.url.path) 存在，但 NanoIngest 没有写入权限")
                )
            }
            return folder
        } catch where error.meansUnavailable {
            return nil
        }
    }

    static var unsafePath: NanoIngestError {
        .invalidTemplate(String(localized: "目录模板包含不安全的路径组件"))
    }

    static func components(_ path: String) throws -> [String] {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\0") }) else {
            throw unsafePath
        }
        return parts
    }

    func directory(_ path: String, create: Bool = false) throws -> MediaFolder {
        try Self.components(path).reduce(self) { try MediaFolder(parent: $0, name: $1, create: create) }
    }

    func file(_ path: String, createParents: Bool = false) throws -> MediaFile {
        let names = try Self.components(path)
        let directory = try names.dropLast().reduce(self) {
            try MediaFolder(parent: $0, name: $1, create: createParents)
        }
        return MediaFile(folder: directory, name: names[names.count - 1])
    }

    /// An open descriptor may outlive a replaced mount or directory. Before
    /// deleting any file, require the selected root to still resolve to it.
    func isCurrentRoot() -> Bool {
        var selected = stat(), opened = stat()
        return lstat(url.path, &selected) == 0 && fstat(descriptor, &opened) == 0
            && selected.st_dev == opened.st_dev && selected.st_ino == opened.st_ino
    }

    /// rmdir semantics prevent concurrent writers or unrelated contents being removed.
    func trimEmptyDirectories() {
        guard let parent, unlinkat(parent.descriptor, url.lastPathComponent, AT_REMOVEDIR) == 0 else { return }
        parent.trimEmptyDirectories()
    }
}

struct FileStamp: Equatable {
    let size: Int64
    let modified: Date
    private let device: dev_t
    private let inode: ino_t
    // Restoring a previous modification time does not restore the status-change time.
    private let changeSeconds: Int
    private let changeNanoseconds: Int

    init(_ handle: FileHandle) throws {
        var info = stat()
        guard fstat(handle.fileDescriptor, &info) == 0 else { throw fileError() }
        try self.init(info)
    }

    init(_ info: stat) throws {
        guard (info.st_mode & S_IFMT) == S_IFREG else { throw MediaFolder.unsafePath }
        size = info.st_size
        modified = Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec)
            + Double(info.st_mtimespec.tv_nsec) / 1_000_000_000)
        device = info.st_dev
        inode = info.st_ino
        changeSeconds = info.st_ctimespec.tv_sec
        changeNanoseconds = info.st_ctimespec.tv_nsec
    }

    func sameFile(as other: Self) -> Bool {
        device == other.device && inode == other.inode
    }
}

struct MediaFile {
    let folder: MediaFolder
    let name: String
    var url: URL { folder.url.appendingPathComponent(name, isDirectory: false) }

    func stamp() throws -> FileStamp {
        var info = stat()
        guard fstatat(folder.descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { throw fileError() }
        return try FileStamp(info)
    }

    func existing() throws -> FileStamp? {
        do { return try stamp() }
        catch POSIXError.ENOENT { return nil }
    }

    func openFile(create: Bool = false, matching stamp: FileStamp? = nil) throws -> FileHandle {
        let flags = (create ? O_WRONLY | O_EXCL | O_CREAT : O_RDONLY | O_NONBLOCK) | O_NOFOLLOW | O_CLOEXEC
        let fd = openat(folder.descriptor, name, flags, 0o600)
        guard fd >= 0 else { throw fileError() }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            let actual = try FileStamp(handle)
            if let stamp, actual != stamp { throw Self.changed }
            return handle
        } catch {
            try? handle.close()
            throw error
        }
    }

    static var changed: NanoIngestError {
        .verificationFailed(String(localized: "读取时源文件发生变化，已保留原件"))
    }

    static var changedDestination: NanoIngestError {
        .verificationFailed(String(localized: "写入期间目标文件发生变化，已保留来源文件"))
    }

    func requireUnchanged(_ expected: FileStamp) throws {
        guard try stamp() == expected else { throw Self.changed }
    }

    func requireDestination(_ expected: FileStamp) throws {
        guard (try? stamp()) == expected else { throw Self.changedDestination }
    }

    func remove(ifUnchanged stamp: FileStamp) throws {
        try requireUnchanged(stamp)
        guard unlinkat(folder.descriptor, name, 0) == 0 else { throw fileError() }
    }
}
