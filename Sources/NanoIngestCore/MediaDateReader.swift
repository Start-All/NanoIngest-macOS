import Foundation

public enum MediaDateReader {
    private static let quickTimeEpochOffset: UInt64 = 2_082_844_800

    public static func bestDate(for url: URL, strategy: FileDateStrategy) -> Date {
        let values = try? url.resourceValues(forKeys: [
            .creationDateKey,
            .contentModificationDateKey
        ])

        switch strategy {
        case .mediaThenCreated:
            return mp4CreationDate(for: url)
                ?? dateFromFilename(url.lastPathComponent)
                ?? values?.creationDate
                ?? values?.contentModificationDate
                ?? Date()
        case .createdThenModified:
            return values?.creationDate
                ?? values?.contentModificationDate
                ?? mp4CreationDate(for: url)
                ?? Date()
        case .modified:
            return values?.contentModificationDate
                ?? values?.creationDate
                ?? Date()
        }
    }

    public static func mp4CreationDate(for url: URL) -> Date? {
        guard ["mp4", "mov"].contains(url.pathExtension.lowercased()),
              let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }

        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = (attributes[.size] as? NSNumber)?.uint64Value,
              let moov = findAtom(
                named: "moov",
                from: 0,
                to: fileSize,
                handle: handle
              ),
              let mvhd = findAtom(
                named: "mvhd",
                from: moov.payloadOffset,
                to: moov.endOffset,
                handle: handle
              ) else {
            return nil
        }

        do {
            try handle.seek(toOffset: mvhd.payloadOffset)
            guard let versionData = try handle.read(upToCount: 1),
                  let version = versionData.first else {
                return nil
            }
            try handle.seek(toOffset: mvhd.payloadOffset + 4)

            let creationSeconds: UInt64
            if version == 1 {
                guard let data = try handle.read(upToCount: 8), data.count == 8 else {
                    return nil
                }
                creationSeconds = readUInt64(data)
            } else {
                guard let data = try handle.read(upToCount: 4), data.count == 4 else {
                    return nil
                }
                creationSeconds = UInt64(readUInt32(data))
            }

            guard creationSeconds > quickTimeEpochOffset else { return nil }
            let unixSeconds = creationSeconds - quickTimeEpochOffset
            let date = Date(timeIntervalSince1970: TimeInterval(unixSeconds))
            let year = Calendar(identifier: .gregorian).component(.year, from: date)
            return (2000...2200).contains(year) ? date : nil
        } catch {
            return nil
        }
    }

    public static func dateFromFilename(_ filename: String) -> Date? {
        let pattern = #"(?<!\d)(20\d{2})[-_]?([01]\d)[-_]?([0-3]\d)(?:[T_ -]?([0-2]\d)(?:[-_]?([0-5]\d))?(?:[-_]?([0-5]\d))?)?(?!\d)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: filename,
                range: NSRange(filename.startIndex..., in: filename)
              ) else {
            return nil
        }

        func value(at index: Int, default fallback: Int) -> Int {
            let range = match.range(at: index)
            guard range.location != NSNotFound,
                  let swiftRange = Range(range, in: filename) else {
                return fallback
            }
            return Int(filename[swiftRange]) ?? fallback
        }

        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = .current
        components.year = value(at: 1, default: 0)
        components.month = value(at: 2, default: 1)
        components.day = value(at: 3, default: 1)
        components.hour = value(at: 4, default: 12)
        components.minute = value(at: 5, default: 0)
        components.second = value(at: 6, default: 0)
        return components.date
    }

    private struct Atom {
        let payloadOffset: UInt64
        let endOffset: UInt64
    }

    private static func findAtom(
        named target: String,
        from start: UInt64,
        to limit: UInt64,
        handle: FileHandle
    ) -> Atom? {
        var offset = start
        while offset + 8 <= limit {
            do {
                try handle.seek(toOffset: offset)
                guard let header = try handle.read(upToCount: 8), header.count == 8 else {
                    return nil
                }

                let shortSize = UInt64(readUInt32(header.prefix(4)))
                let typeData = header.suffix(4)
                let type = String(data: typeData, encoding: .ascii) ?? ""
                var headerSize: UInt64 = 8
                var atomSize = shortSize

                if shortSize == 1 {
                    guard let extended = try handle.read(upToCount: 8), extended.count == 8 else {
                        return nil
                    }
                    atomSize = readUInt64(extended)
                    headerSize = 16
                } else if shortSize == 0 {
                    atomSize = limit - offset
                }

                guard atomSize >= headerSize, offset + atomSize <= limit else {
                    return nil
                }

                if type == target {
                    return Atom(
                        payloadOffset: offset + headerSize,
                        endOffset: offset + atomSize
                    )
                }
                offset += atomSize
            } catch {
                return nil
            }
        }
        return nil
    }

    private static func readUInt32<T: DataProtocol>(_ data: T) -> UInt32 {
        data.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func readUInt64<T: DataProtocol>(_ data: T) -> UInt64 {
        data.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}
