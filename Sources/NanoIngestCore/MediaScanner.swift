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
            && (!source.requireRemovable || volume.isRemovable != false)
            && (!source.requireUSB || contains("USB", volume.deviceProtocol))
    }
}

struct CameraClip {
    let url: URL
    let relativePath: String
    let pathInFolder: String
    let byteCount: Int64
    let modifiedAt: Date
}

/// Discovery distinguishes an empty camera from an unreadable one. In particular,
/// an enumeration failure must not start an automatic "nothing new" eject.
struct MediaScanner {
    let root: MediaFolder
    private let prefix: [String]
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
        prefix = Array(location.pathComponents.dropFirst(mount.pathComponents.count))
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
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey,
                                         .isSymbolicLinkKey]
        var failure: Error?
        guard let files = FileManager.default.enumerator(at: folder.url, includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, error in failure = error; return false }) else {
            throw NanoIngestError.unsupportedSource(String(localized: "无法读取素材目录 \(folder.url.path)"))
        }
        let components = root.url.pathComponents
        for case let url as URL in files where extensions.contains(url.pathExtension.lowercased()) {
            try Task.checkCancellation()
            let metadata = try url.resourceValues(forKeys: keys)
            guard metadata.isRegularFile == true, metadata.isSymbolicLink != true else { continue }
            let pathComponents = url.standardizedFileURL.pathComponents
            guard pathComponents.starts(with: components), let bytes = metadata.fileSize,
                  let date = metadata.contentModificationDate else { throw MediaFolder.unsafePath }
            let parts = Array(pathComponents.dropFirst(components.count))
            let path = parts.joined(separator: "/")
            found[path] = CameraClip(url: url.standardizedFileURL, relativePath: (prefix + parts).joined(separator: "/"),
                                     pathInFolder: path, byteCount: Int64(bytes), modifiedAt: date)
        }
        if let failure { throw failure }
    }
}
