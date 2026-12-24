import Foundation

/// Production paths and live previews share the same substitutions and validation.
public enum TemplateRenderer {
    public static func renderFolder(template: String, date: Date, timeZoneIdentifier: String) throws -> String {
        try Tokens(date, timeZoneIdentifier).folder(template)
    }

    public static func renderFilename(template: String, date: Date, sourceURL: URL,
                                      timeZoneIdentifier: String) throws -> String {
        try Tokens(date, timeZoneIdentifier).filename(template, source: sourceURL)
    }

    public static func path(for profile: IngestProfile, date: Date, sourceURL: URL) throws -> String {
        let tokens = Tokens(date, profile.timeZoneIdentifier)
        let folder = try tokens.folder(profile.folderTemplate)
        let filename = try tokens.filename(profile.filenameTemplate, source: sourceURL)
        return folder.isEmpty ? filename : "\(folder)/\(filename)"
    }

    public static func previewPath(folderTemplate: String, filenameTemplate: String, date: Date,
                                   sourceFilename: String, timeZoneIdentifier: String) -> String {
        let tokens = Tokens(date, timeZoneIdentifier)
        let source = URL(fileURLWithPath: sourceFilename)
        let folder = (try? tokens.folder(folderTemplate)) ?? String(localized: "〈目录模板无效〉")
        let name = (try? tokens.filename(filenameTemplate, source: source)) ?? String(localized: "〈文件名模板无效〉")
        return folder.isEmpty ? name : "\(folder)/\(name)"
    }

    private struct Tokens {
        let dateParts: [String: String]

        init(_ date: Date, _ timeZone: String) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: timeZone) ?? .current
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let year = String(format: "%04d", parts.year ?? 0)
            func two(_ value: Int?) -> String { String(format: "%02d", value ?? 0) }
            let month = two(parts.month), day = two(parts.day)
            let hour = two(parts.hour), minute = two(parts.minute), second = two(parts.second)
            dateParts = [
                "yyyy": year, "MM": month, "dd": day, "HH": hour, "mm": minute, "ss": second,
                "yyyy-MM-dd": "\(year)-\(month)-\(day)", "yyyyMMdd": year + month + day,
                "HHmmss": hour + minute + second
            ]
        }

        func folder(_ template: String) throws -> String {
            let path = render(template).replacingOccurrences(of: "\\", with: "/")
            let names = try path.split(separator: "/").map { component in
                let value = clean(String(component))
                guard !value.isEmpty, value != ".", value != "..", !component.contains("\0") else {
                    throw NanoIngestError.invalidTemplate(String(localized: "目录模板包含不安全的路径组件"))
                }
                return value
            }
            return names.joined(separator: "/")
        }

        func filename(_ template: String, source: URL) throws -> String {
            var value = clean(render(template, source: source))
            guard !value.isEmpty, value != ".", value != ".." else {
                throw NanoIngestError.invalidTemplate(String(localized: "文件名模板生成了空文件名"))
            }
            if !source.pathExtension.isEmpty && (value as NSString).pathExtension.isEmpty {
                value += ".\(source.pathExtension)"
            }
            return value
        }

        private func render(_ template: String, source: URL? = nil) -> String {
            // Substitute each original token once. Braces in a camera file name are literal.
            template.replacing(#/\{([A-Za-z-]+)\}/#) { match in
                let key = String(match.1)
                switch key {
                case "originalName": return source?.lastPathComponent ?? ""
                case "stem": return source?.deletingPathExtension().lastPathComponent ?? ""
                case "extension": return source?.pathExtension ?? ""
                default: return dateParts[key] ?? String(match.0)
                }
            }
        }

        private func clean(_ component: String) -> String {
            component.replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "\\", with: "_")
                .replacingOccurrences(of: ":", with: "_")
                .replacingOccurrences(of: "\0", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
