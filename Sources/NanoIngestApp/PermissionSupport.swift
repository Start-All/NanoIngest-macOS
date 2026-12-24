import Foundation
import NanoIngestCore

enum PermissionState: String, Sendable {
    case checking
    case granted
    case actionRequired
    case notConfigured
    case unavailable
}

struct PermissionCheck: Sendable, Equatable {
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

struct RuleAccess: Equatable, Sendable {
    let source: PermissionCheck
    let destination: PermissionCheck
}

struct AccessReport: Sendable {
    let configuration: AppConfiguration
    let profiles: [UUID: RuleAccess]
    let staging: PermissionCheck

    func aggregate(_ key: KeyPath<RuleAccess, PermissionCheck>) -> PermissionCheck {
        let values = configuration.profiles.filter(\.enabled).compactMap { profiles[$0.id]?[keyPath: key] }
        for state in [PermissionState.actionRequired, .unavailable, .notConfigured, .checking, .granted] {
            if let check = values.first(where: { $0.state == state }) { return check }
        }
        return .notConfigured(String(localized: "没有启用的导入规则"))
    }
}

/// This actor never probes unrelated protected directories. Missing network and
/// camera folders are normal offline states and do not pause the other routes.
actor PermissionSupport {
    func inspect(_ settings: AppConfiguration) -> AccessReport? {
        var updated = settings
        var profiles = [UUID: RuleAccess]()
        for i in updated.profiles.indices where updated.profiles[i].enabled {
            guard !Task.isCancelled else { return nil }
            var rule = updated.profiles[i]
            rule.destination = rule.destination.refreshedIfStale
            rule.source.authorizationFolder = rule.source.authorizationFolder.refreshedIfStale
            profiles[rule.id] = RuleAccess(source: checkSource(rule.source),
                                            destination: checkStorage(rule.destination, queue: false))
            updated.profiles[i] = rule
        }
        guard !Task.isCancelled else { return nil }
        let staging: PermissionCheck
        if updated.profiles.contains(where: { $0.enabled && $0.destination.isConfigured && $0.transferMode != .directOnly })
            || updated.stagingFolder.bookmarkData != nil {
            updated.stagingFolder = updated.stagingFolder.refreshedIfStale
            staging = checkStorage(updated.stagingFolder, queue: true)
        } else {
            staging = .notConfigured(String(localized: "需要暂存时才会使用此目录"))
        }
        return AccessReport(configuration: updated, profiles: profiles, staging: staging)
    }

    func fileURL(_ reference: FolderReference, path: String) throws -> URL {
        try reference.existingFileURL(relativePath: path)
    }

    func folderURL(_ reference: FolderReference) throws -> URL {
        let url = try reference.resolvedURL()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return url
    }

    func checkSource(_ source: SourceMatcher) -> PermissionCheck {
        guard source.authorizationFolder.isConfigured else {
            return .notConfigured(String(localized: "尚未授权 Nano 的 DCIM 文件夹"))
        }
        do {
            if try source.authorizationFolder.readableSource(folders: source.relativeFolders) {
                return .granted(String(localized: "Nano 的 DCIM 授权位置和素材目录均可读取"))
            }
            return .actionRequired(String(localized: "可以读取 Nano，但没有找到配置的素材目录"))
        } catch where error.folderUnavailable {
            return .unavailable(String(localized: "Nano 当前未连接，或已授权路径已经移动"))
        } catch {
            return .actionRequired(String(localized: "Nano 授权无效：\(error.localizedDescription)"))
        }
    }

    func checkStorage(_ reference: FolderReference, queue: Bool, test: Bool = false) -> PermissionCheck {
        guard reference.isConfigured else {
            return .notConfigured(queue ? String(localized: "尚未选择本地待传文件夹")
                                  : String(localized: "尚未选择 NAS 目标文件夹"))
        }
        let offline: PermissionCheck = .unavailable(queue ? String(localized: "本地待传文件夹尚未创建或路径已经移动")
                                                   : String(localized: "NAS 当前未挂载，目标将在连接后重新检查"))
        do {
            if test {
                try reference.testWrite(createQueue: queue)
                return .granted(String(localized: "已成功写入并移除测试文件"))
            }
            guard try reference.writableDestination() else { return offline }
            return .granted(queue ? String(localized: "本地待传文件夹存在且系统报告为可写")
                             : String(localized: "NAS 目标存在且系统报告为可写"))
        } catch where error.folderUnavailable {
            return offline
        } catch {
            return .actionRequired(error.localizedDescription)
        }
    }
}
