import Foundation

public enum TemplateRenderer {
    public static func renderFolder(
        template: String,
        date: Date,
        timeZoneIdentifier: String
    ) throws -> String {
        let rendered = substitute(
            template: template,
            date: date,
            sourceURL: nil,
            timeZoneIdentifier: timeZoneIdentifier
        )

        let components = rendered
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }

        for component in components {
            if component.isEmpty || component == "." || component == ".." || component.contains("\0") {
                throw NanoIngestError.invalidTemplate(String(localized: "目录模板包含不安全的路径组件"))
            }
        }
        return components.map(sanitizePathComponent).joined(separator: "/")
    }

    public static func renderFilename(
        template: String,
        date: Date,
        sourceURL: URL,
        timeZoneIdentifier: String
    ) throws -> String {
        var rendered = substitute(
            template: template,
            date: date,
            sourceURL: sourceURL,
            timeZoneIdentifier: timeZoneIdentifier
        )
        rendered = sanitizePathComponent(rendered)

        guard !rendered.isEmpty, rendered != ".", rendered != ".." else {
            throw NanoIngestError.invalidTemplate(String(localized: "文件名模板生成了空文件名"))
        }

        let sourceExtension = sourceURL.pathExtension
        if !sourceExtension.isEmpty && URL(fileURLWithPath: rendered).pathExtension.isEmpty {
            rendered += ".\(sourceExtension)"
        }
        return rendered
    }

    public static func previewPath(
        folderTemplate: String,
        filenameTemplate: String,
        date: Date,
        sourceFilename: String,
        timeZoneIdentifier: String
    ) -> String {
        let sourceURL = URL(fileURLWithPath: sourceFilename)
        let folder = (try? renderFolder(
            template: folderTemplate,
            date: date,
            timeZoneIdentifier: timeZoneIdentifier
        )) ?? String(localized: "〈目录模板无效〉")
        let filename = (try? renderFilename(
            template: filenameTemplate,
            date: date,
            sourceURL: sourceURL,
            timeZoneIdentifier: timeZoneIdentifier
        )) ?? String(localized: "〈文件名模板无效〉")
        return folder.isEmpty ? filename : "\(folder)/\(filename)"
    }

    private static func substitute(
        template: String,
        date: Date,
        sourceURL: URL?,
        timeZoneIdentifier: String
    ) -> String {
        let timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        let calendar = Calendar(identifier: .gregorian)
        let components = calendar.dateComponents(
            in: timeZone,
            from: date
        )

        let originalName = sourceURL?.lastPathComponent ?? ""
        let extensionName = sourceURL?.pathExtension ?? ""
        let stem = sourceURL?.deletingPathExtension().lastPathComponent ?? ""
        let replacements: [(String, String)] = [
            ("{yyyy-MM-dd}", String(
                format: "%04d-%02d-%02d",
                components.year ?? 0,
                components.month ?? 0,
                components.day ?? 0
            )),
            ("{yyyyMMdd}", String(
                format: "%04d%02d%02d",
                components.year ?? 0,
                components.month ?? 0,
                components.day ?? 0
            )),
            ("{HHmmss}", String(
                format: "%02d%02d%02d",
                components.hour ?? 0,
                components.minute ?? 0,
                components.second ?? 0
            )),
            ("{yyyy}", String(format: "%04d", components.year ?? 0)),
            ("{MM}", String(format: "%02d", components.month ?? 0)),
            ("{dd}", String(format: "%02d", components.day ?? 0)),
            ("{HH}", String(format: "%02d", components.hour ?? 0)),
            ("{mm}", String(format: "%02d", components.minute ?? 0)),
            ("{ss}", String(format: "%02d", components.second ?? 0)),
            ("{originalName}", originalName),
            ("{stem}", stem),
            ("{extension}", extensionName)
        ]

        return replacements.reduce(template) { partial, replacement in
            partial.replacingOccurrences(of: replacement.0, with: replacement.1)
        }
    }

    private static func sanitizePathComponent(_ value: String) -> String {
        value
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
