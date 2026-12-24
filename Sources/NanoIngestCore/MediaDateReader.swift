import Foundation

/// Prefer a capture instant from the media container. File names that omit a
/// time zone remain local wall time for compatibility with previous imports.
public enum MediaDateReader {
    private static let quickTimeEpoch: UInt64 = 2_082_844_800
    private static let filenamePattern = try? NSRegularExpression(
        // Capture invalid two-digit times too. Calendar validation must reject
        // the whole timestamp rather than silently falling back to date-only noon.
        pattern: #"(?<!\d)(20[0-9]{2})[-_]?([0-9]{2})[-_]?([0-9]{2})(?:[T_ -]?([0-9]{2})(?:[-_]?([0-9]{2}))?(?:[-_]?([0-9]{2}))?)?(?!\d)"#
    )

    public static func bestDate(for url: URL, strategy: FileDateStrategy) -> Date {
        bestDate(for: url, strategy: strategy) { mp4CreationDate(for: url) }
    }

    static func bestDate(for file: MediaFile, strategy: FileDateStrategy) -> Date {
        bestDate(for: file.url, strategy: strategy) {
            guard isMovie(file.url), let handle = try? file.openFile() else { return nil }
            return creationDate(in: handle)
        }
    }

    private static func bestDate(for url: URL, strategy: FileDateStrategy, media: () -> Date?) -> Date {
        if strategy == .mediaThenCreated,
           let captured = media() ?? dateFromFilename(url.lastPathComponent) { return captured }
        let dates = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        switch strategy {
        case .mediaThenCreated: return dates?.creationDate ?? dates?.contentModificationDate ?? Date()
        case .createdThenModified: return dates?.creationDate ?? dates?.contentModificationDate ?? media() ?? Date()
        case .modified: return dates?.contentModificationDate ?? dates?.creationDate ?? Date()
        }
    }

    public static func dateFromFilename(_ filename: String) -> Date? {
        guard let match = filenamePattern?.firstMatch(in: filename, range: NSRange(filename.startIndex..., in: filename))
            else { return nil }
        func number(_ index: Int, fallback: Int = 0) -> Int {
            guard let range = Range(match.range(at: index), in: filename) else { return fallback }
            return Int(filename[range]) ?? fallback
        }

        var parts = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .current)
        parts.year = number(1)
        parts.month = number(2)
        parts.day = number(3)
        parts.hour = number(4, fallback: 12)
        parts.minute = number(5)
        parts.second = number(6)
        return parts.isValidDate ? parts.date : nil
    }

    public static func mp4CreationDate(for url: URL) -> Date? {
        guard isMovie(url), let file = try? FileHandle(forReadingFrom: url) else { return nil }
        return creationDate(in: file)
    }

    private static func isMovie(_ url: URL) -> Bool {
        ["mov", "mp4"].contains(url.pathExtension.lowercased())
    }

    private static func creationDate(in file: FileHandle) -> Date? {
        defer { try? file.close() }
        do {
            let end = try file.seekToEnd()
            guard let movie = try atom("moov", in: 0..<end, file: file),
                  let header = try atom("mvhd", in: movie, file: file),
                  header.upperBound - header.lowerBound >= 8 else { return nil }
            try file.seek(toOffset: header.lowerBound)
            let bytes = min(12, Int(header.upperBound - header.lowerBound))
            guard let data = try file.read(upToCount: bytes), data.count == bytes else { return nil }
            let seconds: UInt64
            switch data[0] {
            case 0: seconds = unsigned(data[4..<8])
            case 1 where bytes == 12: seconds = unsigned(data[4..<12])
            default: return nil
            }
            guard seconds >= quickTimeEpoch else { return nil }
            let date = Date(timeIntervalSince1970: Double(seconds - quickTimeEpoch))
            guard (2000...2200).contains(Calendar(identifier: .gregorian).component(.year, from: date))
                else { return nil }
            return date
        } catch {
            return nil
        }
    }

    /// Only read atom headers. Large video payloads are skipped with a seek. Bound
    /// lengths by the current parent before adding them to an untrusted offset.
    private static func atom(_ name: String, in range: Range<UInt64>,
                             file: FileHandle) throws -> Range<UInt64>? {
        var offset = range.lowerBound
        while range.upperBound - offset >= 8 {
            try file.seek(toOffset: offset)
            guard let header = try file.read(upToCount: 8), header.count == 8 else { return nil }
            let remaining = range.upperBound - offset
            var length = unsigned(header.prefix(4))
            var headerLength: UInt64 = 8
            if length == 1 {
                guard remaining >= 16, let extended = try file.read(upToCount: 8),
                      extended.count == 8 else { return nil }
                length = unsigned(extended)
                headerLength = 16
            } else if length == 0 {
                length = remaining
            }
            guard length >= headerLength, length <= remaining else { return nil }
            if header.suffix(4).elementsEqual(name.utf8) {
                return (offset + headerLength)..<(offset + length)
            }
            offset += length
        }
        return nil
    }

    private static func unsigned<T: DataProtocol>(_ data: T) -> UInt64 {
        data.reduce(0) { ($0 << 8) | UInt64($1) }
    }
}
