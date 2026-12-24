import Darwin
import Foundation

public extension IngestProfile {
    func matches(_ volume: VolumeDescriptor) -> Bool {
        guard enabled, !volume.isNetwork else { return false }
        func exact(_ pattern: String, _ value: String) -> Bool {
            pattern.isEmpty || pattern.caseInsensitiveCompare(value) == .orderedSame
        }
        func contains(_ pattern: String, _ value: String) -> Bool {
            pattern.isEmpty || value.localizedCaseInsensitiveContains(pattern)
        }
        return exact(source.volumeUUID, volume.volumeUUID)
            && exact(source.volumeName, volume.volumeName)
            && contains(source.deviceVendor, volume.deviceVendor)
            && contains(source.deviceModel, volume.deviceModel)
            && (!source.requireRemovable || volume.isRemovable == true)
            && (!source.requireUSB || contains("USB", volume.deviceProtocol))
    }
}

struct CameraClip {
    let url: URL
    let relativePath: String
    let pathInFolder: String
    let stamp: FileStamp
    var byteCount: Int64 { stamp.size }
    var modifiedAt: Date { stamp.modified }
}

/// Discovery distinguishes an empty camera from an unreadable one. In particular,
/// an enumeration failure must not start an automatic "nothing new" eject.
struct MediaScanner {
    let root: MediaFolder
    private let prefix: [String]
    private let rootComponents: [String]
    private let matcher: SourceMatcher

    init(volume: VolumeDescriptor, matcher: SourceMatcher) throws {
        let mount = volume.mountURL.standardizedFileURL
        let location = try matcher.authorizationFolder.isConfigured
            ? matcher.authorizationFolder.resolvedURL() : mount
        root = try MediaFolder(location)
        let actual = location.resolvingSymlinksInPath().pathComponents
        let expected = mount.resolvingSymlinksInPath().pathComponents
        guard actual.starts(with: expected), location.pathComponents.starts(with: mount.pathComponents) else {
            throw NanoIngestError.unsupportedSource(
                String(localized: "已授权的素材位置不属于当前连接的 Nano，请重新选择该设备的 DCIM 文件夹")
            )
        }
        // Distinct spellings of the same directory on a case-insensitive card
        // must lead to one scan key and one deletion decision.
        prefix = Array(actual.dropFirst(expected.count))
        rootComponents = actual
        self.matcher = matcher
    }

    func clips() throws -> [CameraClip] {
        let extensions = Set(matcher.fileExtensions.map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased()
        }.filter { !$0.isEmpty })
        guard !extensions.isEmpty else {
            throw NanoIngestError.missingConfiguration(String(localized: "至少选择一种素材扩展名"))
        }
        var found = [String: CameraClip]()
        var scanned = false
        for relative in matcher.relativeFolders {
            let folder: MediaFolder
            let path = relative.replacingOccurrences(of: "\\", with: "/")
            do {
                folder = try path == "." || path.isEmpty ? root : root.directory(path)
            } catch POSIXError.ENOENT { continue }
            try scan(folder, extensions: extensions, into: &found)
            scanned = true
        }
        guard scanned else {
            let missing = matcher.relativeFolders.joined(separator: String(localized: "、"))
            throw NanoIngestError.unsupportedSource(String(localized: "没有找到配置的素材目录：\(missing)"))
        }
        return found.values.sorted { $0.relativePath < $1.relativePath }
    }

    private func scan(_ folder: MediaFolder, extensions: Set<String>,
                      into found: inout [String: CameraClip]) throws {
        let location = folder.url.resolvingSymlinksInPath()
        guard location.pathComponents.starts(with: rootComponents), folder.isCurrentRoot() else {
            throw MediaFolder.unsafePath
        }
        var failure: Error?
        guard let files = FileManager.default.enumerator(at: location, includingPropertiesForKeys: [],
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, error in failure = error; return false }) else {
            throw NanoIngestError.unsupportedSource(String(localized: "无法读取素材目录 \(folder.url.path)"))
        }
        for case let url as URL in files {
            try Task.checkCancellation()
            guard extensions.contains(url.pathExtension.lowercased()) else { continue }
            let pathComponents = url.standardizedFileURL.pathComponents
            guard pathComponents.starts(with: rootComponents) else { throw MediaFolder.unsafePath }
            var info = stat()
            guard lstat(url.path, &info) == 0 else { throw fileError() }
            guard (info.st_mode & S_IFMT) == S_IFREG else { continue }
            let parts = Array(pathComponents.dropFirst(rootComponents.count))
            let path = parts.joined(separator: "/")
            found[path] = CameraClip(url: url.standardizedFileURL, relativePath: (prefix + parts).joined(separator: "/"),
                                     pathInFolder: path, stamp: try FileStamp(info))
        }
        if let failure { throw failure }
    }
}
