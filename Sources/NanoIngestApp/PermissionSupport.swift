import Darwin
import Foundation
import NanoIngestCore

enum PermissionState: String, Sendable {
    case checking
    case granted
    case actionRequired
    case notConfigured
    case unavailable
}

struct PermissionCheck: Sendable {
    var state: PermissionState
    var detail: String

    static func checking(_ detail: String = String(localized: "正在检查…")) -> PermissionCheck {
        PermissionCheck(state: .checking, detail: detail)
    }

    static func granted(_ detail: String) -> PermissionCheck {
        PermissionCheck(state: .granted, detail: detail)
    }

    static func actionRequired(_ detail: String) -> PermissionCheck {
        PermissionCheck(state: .actionRequired, detail: detail)
    }

    static func notConfigured(_ detail: String) -> PermissionCheck {
        PermissionCheck(state: .notConfigured, detail: detail)
    }

    static func unavailable(_ detail: String) -> PermissionCheck {
        PermissionCheck(state: .unavailable, detail: detail)
    }
}

enum PermissionSupport {
    static func checkFullDiskAccess() -> PermissionCheck {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let protectedFolders = [
            "Library/Application Support/com.apple.TCC",
            "Library/Safari",
            "Library/Messages",
            "Library/Mail"
        ].map {
            home.appendingPathComponent($0, isDirectory: true)
        }

        var foundProtectedFolder = false
        for folder in protectedFolders {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(
                atPath: folder.path,
                isDirectory: &isDirectory
            ), isDirectory.boolValue else {
                continue
            }
            foundProtectedFolder = true
            do {
                _ = try FileManager.default.contentsOfDirectory(
                    at: folder,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
                return .granted(String(localized: "完全磁盘访问已通过实际读取检查"))
            } catch where isPermissionError(error) {
                continue
            } catch {
                continue
            }
        }

        if foundProtectedFolder {
            return .actionRequired(
                String(localized: "无法读取受保护的系统数据目录；请在系统设置中允许 NanoIngest 完全磁盘访问")
            )
        }
        return .actionRequired(
            String(localized: "无法可靠验证完全磁盘访问；请在系统设置中添加并启用 NanoIngest")
        )
    }

    static func checkSource(
        _ reference: FolderReference,
        relativeFolders: [String]
    ) -> PermissionCheck {
        guard reference.isConfigured else {
            return .notConfigured(String(localized: "尚未授权 Nano 的 DCIM 文件夹"))
        }

        do {
            let resolution = try reference.resolve()
            let scoped = resolution.url.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    resolution.url.stopAccessingSecurityScopedResource()
                }
            }

            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(
                atPath: resolution.url.path,
                isDirectory: &isDirectory
            ), isDirectory.boolValue else {
                return .unavailable(String(localized: "Nano 当前未连接，或已授权路径已经移动"))
            }

            _ = try FileManager.default.contentsOfDirectory(
                at: resolution.url,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            let hasMediaFolder = relativeFolders.contains { relative in
                guard let folder = safeRelativeURL(relative, under: resolution.url) else {
                    return false
                }
                var folderIsDirectory: ObjCBool = false
                return FileManager.default.fileExists(
                    atPath: folder.path,
                    isDirectory: &folderIsDirectory
                ) && folderIsDirectory.boolValue
            }
            guard hasMediaFolder else {
                return .unavailable(String(localized: "可以读取 Nano，但没有找到配置的素材目录"))
            }
            return .granted(
                resolution.isStale
                    ? String(localized: "Nano 可读，但文件夹授权需要刷新")
                    : String(localized: "Nano 的 DCIM 授权位置和素材目录均可读取")
            )
        } catch where isPermissionError(error) {
            return .actionRequired(String(localized: "Nano 已连接，但读取被 macOS 拒绝"))
        } catch {
            return .actionRequired(String(localized: "Nano 授权无效：\(error.localizedDescription)"))
        }
    }

    static func checkDestination(_ reference: FolderReference) -> PermissionCheck {
        guard reference.isConfigured else {
            return .notConfigured(String(localized: "尚未选择 NAS 目标文件夹"))
        }
        return checkExistingWritableFolder(
            reference,
            unavailableMessage: String(localized: "NAS 当前未挂载，目标将在连接后重新检查"),
            grantedMessage: String(localized: "NAS 目标存在且系统报告为可写")
        )
    }

    static func checkStaging(_ reference: FolderReference) -> PermissionCheck {
        guard reference.isConfigured else {
            return .notConfigured(String(localized: "尚未选择本地待传文件夹"))
        }
        return checkExistingWritableFolder(
            reference,
            unavailableMessage: String(localized: "本地待传文件夹尚未创建或路径已经移动"),
            grantedMessage: String(localized: "本地待传文件夹存在且系统报告为可写")
        )
    }

    static func testWritableFolder(
        _ reference: FolderReference,
        createIfMissing: Bool
    ) throws -> URL {
        let resolution = try reference.resolve()
        let url = resolution.url
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }

        if createIfMissing {
            try FileManager.default.createDirectory(
                at: url,
                withIntermediateDirectories: true
            )
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(
            atPath: url.path,
            isDirectory: &isDirectory
        ), isDirectory.boolValue else {
            throw NanoIngestError.destinationUnavailable(url.path)
        }

        let probe = url.appendingPathComponent(
            ".nanoingest-permission-test-\(UUID().uuidString)"
        )
        try Data("NanoIngest permission test".utf8).write(
            to: probe,
            options: .atomic
        )
        try FileManager.default.removeItem(at: probe)
        return url
    }

    static func aggregate(
        _ checks: [PermissionCheck],
        empty: PermissionCheck
    ) -> PermissionCheck {
        guard !checks.isEmpty else { return empty }
        if let failed = checks.first(where: { $0.state == .actionRequired }) {
            return failed
        }
        if checks.allSatisfy({ $0.state == .granted }) {
            return .granted(String(localized: "所有已启用规则均已通过检查"))
        }
        if let unavailable = checks.first(where: { $0.state == .unavailable }) {
            return unavailable
        }
        if let unconfigured = checks.first(where: { $0.state == .notConfigured }) {
            return unconfigured
        }
        return checks[0]
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain {
            return nsError.code == Int(EACCES) || nsError.code == Int(EPERM)
        }
        if nsError.domain == NSCocoaErrorDomain {
            return nsError.code == NSFileReadNoPermissionError
                || nsError.code == NSFileWriteNoPermissionError
        }
        return false
    }

    private static func checkExistingWritableFolder(
        _ reference: FolderReference,
        unavailableMessage: String,
        grantedMessage: String
    ) -> PermissionCheck {
        do {
            let resolution = try reference.resolve()
            let url = resolution.url
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(
                atPath: url.path,
                isDirectory: &isDirectory
            ), isDirectory.boolValue else {
                return .unavailable(unavailableMessage)
            }
            guard FileManager.default.isWritableFile(atPath: url.path) else {
                return .actionRequired(String(localized: "路径存在，但 NanoIngest 没有写入权限"))
            }
            return .granted(
                resolution.isStale
                    ? String(localized: "\(grantedMessage)，但文件夹授权需要刷新")
                    : grantedMessage
            )
        } catch where isPermissionError(error) {
            return .actionRequired(String(localized: "路径存在，但访问被 macOS 拒绝"))
        } catch {
            return .unavailable(String(localized: "\(unavailableMessage)：\(error.localizedDescription)"))
        }
    }

    private static func safeRelativeURL(_ relative: String, under root: URL) -> URL? {
        let components = relative
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        guard !components.contains("..") else { return nil }
        let url = components.reduce(root) {
            $0.appendingPathComponent($1)
        }.standardizedFileURL
        let rootPath = root.standardizedFileURL.path
        guard url.path == rootPath || url.path.hasPrefix(rootPath + "/") else {
            return nil
        }
        return url
    }
}
