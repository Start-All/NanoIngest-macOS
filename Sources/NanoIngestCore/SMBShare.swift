import Foundation

/// A connection request contains only an SMB server, optional port and share.
/// Finder and Keychain own authentication. Credentials, query parameters and
/// nested folder names from the system remount URL do not enter the settings.
public struct SMBShare: Equatable, Sendable {
    public let url: URL
    public let host: String
    public let share: String
    private let port: Int

    public init?(_ value: String) {
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !raw.contains("\\"), !raw.contains("\0") else { return nil }
        let text = raw.contains("://") ? raw : "smb://\(raw)"
        guard let parsed = URLComponents(string: text), parsed.scheme?.lowercased() == "smb",
              parsed.rangeOfPort == nil || parsed.port != nil,
              text.dropFirst("smb://".count).prefix(while: { !"/?#".contains($0) }).last != ":",
              let name = parsed.percentEncodedHost?.removingPercentEncoding?.lowercased(), !name.isEmpty,
              name.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              name.rangeOfCharacter(from: .controlCharacters) == nil,
              name.rangeOfCharacter(from: CharacterSet(charactersIn: "@/\\?#")) == nil,
              let path = parsed.percentEncodedPath.split(separator: "/").first?.removingPercentEncoding,
              !path.isEmpty, path != ".", path != "..", !path.contains("/"), !path.contains("\\"),
              path.rangeOfCharacter(from: .controlCharacters) == nil,
              (1...65535).contains(parsed.port ?? 445) else { return nil }

        var clean = URLComponents()
        clean.scheme = "smb"
        clean.host = name
        clean.port = parsed.port
        clean.path = "/" + path
        guard let address = clean.url, address.host != nil else { return nil }
        url = address
        share = path
        port = parsed.port ?? 445
        var normalized = name.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if normalized.hasSuffix(".local") { normalized.removeLast(6) }
        guard !normalized.isEmpty else { return nil }
        host = normalized
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.host == rhs.host && lhs.port == rhs.port && lhs.share.caseInsensitiveCompare(rhs.share) == .orderedSame
    }

    public func discoveryName(override: String) -> String {
        let name = override.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? (host.split(separator: ".").first.map(String.init) ?? host) : name
    }
}

/// Suppress repeated automatic Finder requests without polling on a timer.
public struct ConnectionGate: Sendable {
    private var last: (share: SMBShare, time: TimeInterval)?
    public init() {}

    public mutating func request(_ share: SMBShare, manual: Bool, mounted: Bool,
                                 now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard !mounted else { return false }
        if !manual, let last, last.share == share, now - last.time < 30 { return false }
        last = (share, now)
        return true
    }
}
