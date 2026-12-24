#!/usr/bin/env swift
import Foundation

// Run from the repository root after swift build -emit-localized-strings.
func require(_ ok: Bool, _ message: String) {
    guard ok else {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}

func table(_ language: String, _ name: String) throws -> [String: String] {
    let file = "Packaging/\(language).lproj/\(name).strings"
    let data = try Data(contentsOf: URL(fileURLWithPath: file))
    let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
    guard let values else { throw CocoaError(.propertyListReadCorrupt) }
    let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
    require(lines.filter { $0.hasPrefix("\"") }.count == values.count,
            "Duplicate keys or multiline definitions in \(file)")
    return values
}

func arguments(_ text: String) -> [String] {
    // Width and zero padding can differ between a Chinese date and an English date.
    text.matches(of: #/%[0-9]*(lld|llu|ld|lu|d|u|f|@|%)/#).map { String($0.1) }
}

struct Extraction: Decodable {
    struct Entry: Decodable { let key: String }
    let tables: [String: [Entry]]
}

require(CommandLine.arguments.count == 2, "Pass the directory of compiler .stringsdata files.")
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
var keys = Set<String>()
for file in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
    where file.pathExtension == "stringsdata" {
    let data = try JSONDecoder().decode(Extraction.self, from: Data(contentsOf: file))
    for entry in data.tables["Localizable"] ?? [] {
        // SwiftUI also emits language-independent names, symbols and format strings.
        if entry.key.range(of: #"[\p{sc=Han}、，；：（）。“”]"#, options: .regularExpression) != nil {
            keys.insert(entry.key)
        }
    }
}
require(!keys.isEmpty, "No application messages found in compiler output.")
for name in ["Localizable", "InfoPlist"] {
    let zh = try table("zh-Hans", name)
    let en = try table("en", name)
    let expected = name == "Localizable" ? keys : [
        "NSLocalNetworkUsageDescription",
        "NSNetworkVolumesUsageDescription",
        "NSRemovableVolumesUsageDescription"
    ]
    for catalog in [zh, en] {
        let differences = expected.symmetricDifference(catalog.keys)
        require(differences.isEmpty, "Check \(name) keys \(differences.sorted())")
    }
    for key in expected {
        guard let translation = en[key], let original = zh[key] else { exit(1) }
        require(!translation.isEmpty && !original.isEmpty, "Empty translation in \(name)")
        require(translation.range(of: #"\p{sc=Han}"#, options: .regularExpression) == nil,
                "Untranslated English entry for \(key)")
        require(arguments(original) == arguments(key) && arguments(translation) == arguments(key),
                "Format argument mismatch for \(key)")
    }
    print("Verified \(expected.count) \(name) entries in English and Simplified Chinese.")
}

// Use each compiled table explicitly, independent of the runner's language.
// Check real interpolation as well as argument types. In particular, a year
// formatted as an integer would gain a thousands separator in English.
for language in ["en", "zh-Hans"] {
    guard let bundle = Bundle(path: "Packaging/\(language).lproj") else {
        throw CocoaError(.fileNoSuchFile)
    }
    let isEnglish = language == "en"
    let sampleDate = String(localized: "\(String(2026))年\(1)月\(9)日", bundle: bundle)
    let count = String(localized: "（\(2)）", bundle: bundle)
    let button = String(localized: "立即补传\(count)", bundle: bundle)
    let filename = "DJI_0001.MP4"
    let status = String(localized: "正在传输 \(filename)", bundle: bundle)
    require(sampleDate == (isEnglish ? "2026-01-09" : "2026年1月9日"), "Capture date mismatch")
    require(button == (isEnglish ? "Resume Now (2)" : "立即补传（2）"), "Queue label mismatch")
    require(status == (isEnglish ? "Transferring " : "正在传输 ") + filename, "Filename mismatch")
    let one = String(localized: "1 个文件待补传", bundle: bundle)
    let several = String(localized: "\(2) 个文件待补传", bundle: bundle)
    require(one == (isEnglish ? "1 file waiting to transfer" : "1 个文件待补传"), "Singular mismatch")
    require(several == (isEnglish ? "2 files waiting to transfer" : "2 个文件待补传"), "Plural mismatch")
}
print("Localized dates, queue counts and filenames passed.")
