import Foundation

public struct FolderReference: Codable, Hashable, Sendable {
    public var displayPath: String
    public var bookmarkData: Data?

    public init(displayPath: String = "", bookmarkData: Data? = nil) {
        self.displayPath = displayPath
        self.bookmarkData = bookmarkData
    }

    public var isConfigured: Bool {
        !displayPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bookmarkData != nil
    }

    var identity: String { NSString(string: displayPath).expandingTildeInPath }

    // A restored or moved bookmark can still resolve on the right camera
    // but point to a different set of originals than the rule describes.
    private func identifies(_ location: URL) -> Bool {
        let path = identity
        guard location.isFileURL, path.hasPrefix("/"), !path.contains("\0") else { return false }
        let expected = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        return expected.path == location.standardizedFileURL.path
            || expected.resolvingSymlinksInPath().path == location.resolvingSymlinksInPath().path
    }

    public func resolve() throws -> FolderResolution {
        if let bookmarkData {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope, .withoutMounting, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            guard identifies(url) else {
                throw NanoIngestError.missingConfiguration(String(localized: "授权位置与所选路径不一致。请重新选择文件夹。"))
            }
            return FolderResolution(
                url: url.standardizedFileURL,
                isStale: isStale
            )
        }

        let expanded = identity
        guard expanded.hasPrefix("/"), !expanded.contains("\0") else {
            throw NanoIngestError.missingConfiguration(String(localized: "尚未选择文件夹"))
        }
        return FolderResolution(
            url: URL(
                fileURLWithPath: expanded,
                isDirectory: true
            ).standardizedFileURL,
            isStale: false
        )
    }

    public func resolvedURL() throws -> URL {
        try resolve().url
    }

    public static func make(from url: URL) throws -> FolderReference {
        let standardized = url.standardizedFileURL
        let bookmark = try standardized.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        return FolderReference(displayPath: standardized.path, bookmarkData: bookmark)
    }
}

public struct FolderResolution: Hashable, Sendable {
    public var url: URL
    public var isStale: Bool

    public init(url: URL, isStale: Bool) {
        self.url = url
        self.isStale = isStale
    }
}
