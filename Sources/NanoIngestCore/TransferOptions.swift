import Foundation

public enum VerificationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case size
    case sha256

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return String(localized: "不额外校验")
        case .size: return String(localized: "检查文件大小")
        case .sha256: return String(localized: "SHA-256 完整校验")
        }
    }
}

public enum ConflictPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case rename
    case skip
    case replace

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rename: return String(localized: "内容不同则自动编号")
        case .skip: return String(localized: "跳过已存在文件")
        case .replace: return String(localized: "校验后替换")
        }
    }
}

public enum TransferMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case directWithStaging
    case alwaysStage
    case directOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .directWithStaging: return String(localized: "NAS 在线时直传，否则暂存")
        case .alwaysStage: return String(localized: "总是先暂存，再传 NAS")
        case .directOnly: return String(localized: "只直传，不使用暂存")
        }
    }
}

public enum FileDateStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    case mediaThenCreated
    case createdThenModified
    case modified

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mediaThenCreated: return String(localized: "媒体拍摄时间优先")
        case .createdThenModified: return String(localized: "文件创建时间优先")
        case .modified: return String(localized: "文件修改时间")
        }
    }
}
