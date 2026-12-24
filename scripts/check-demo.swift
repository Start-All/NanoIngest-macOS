#!/usr/bin/env swift
import Foundation
import ImageIO

// Inspect the exported previews without printing embedded fields or pixels.
// The contents of the visible UI still need human review.
func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

func require(_ condition: Bool, _ reason: String) {
    if !condition { fail(reason) }
}

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "docs/media", isDirectory: true)
let names = ["overview", "setup", "transfer", "ledger", "import", "offline"]
let languages = ["en", "zh-Hans"]
var expected = Set<String>()
var frames = 0

for scene in names {
    let animated = scene == "import" || scene == "offline"
    var reference: [Double]?
    for language in languages {
        let name = scene + "-" + language + (animated ? ".gif" : ".png")
        expected.insert(name)
        let url = root.appendingPathComponent(name)
        guard let file = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              file.isRegularFile == true && file.isSymbolicLink != true else { fail("Missing demo file \(name)") }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            fail("Could not read \(name)")
        }
        let type = CGImageSourceGetType(source) as String?
        require(type == (animated ? "com.compuserve.gif" : "public.png"), "Unexpected format in \(name)")
        let count = CGImageSourceGetCount(source)
        require(animated ? (2...120).contains(count) : count == 1, "Unexpected frame count in \(name)")
        var timing = [Double]()
        let document = CGImageSourceCopyProperties(source, nil) as? [String: Any] ?? [:]
        require(Set(document.keys).isSubset(of: ["FileSize", "{GIF}"]), "Review container metadata in \(name)")
        for index in 0..<count {
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil),
                  let metadata = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] else {
                fail("Missing frame in \(name)")
            }
            frames += 1
            require(image.width >= 900 && image.height >= 580, "Check resolution in \(name)")
            let fields = ["ColorModel", "Depth", "PixelHeight", "PixelWidth", "HasAlpha", "ProfileName",
                          "{Exif}", "{PNG}", "{GIF}"]
            require(Set(metadata.keys).isSubset(of: fields), "Review image metadata in \(name)")
            let exif = metadata["{Exif}"] as? [String: Any] ?? [:]
            require(Set(exif.keys).isSubset(of: ["PixelXDimension", "PixelYDimension"]), "Review EXIF in \(name)")
            let png = metadata["{PNG}"] as? [String: Any] ?? [:]
            require(Set(png.keys).isSubset(of: ["Chromaticities", "Gamma", "InterlaceType", "sRGBIntent"]),
                    "Review PNG metadata in \(name)")
            if let profile = metadata["ProfileName"] as? String {
                require(["sRGB IEC61966-2.1", "sRGB", "Display P3", "Generic RGB Profile"].contains(profile),
                        "Review the embedded color profile in \(name)")
            }
            if animated {
                let gif = metadata["{GIF}"] as? [String: Any] ?? [:]
                require(Set(gif.keys).isSubset(of: ["DelayTime", "UnclampedDelayTime"]), "Review GIF in \(name)")
                let delay = gif["DelayTime"] as? Double ?? 0
                require(delay > 0 && delay <= 5, "Check timing in \(name)")
                timing.append(delay)
            }
        }
        if let reference { require(timing == reference, "The two demos have different timing") }
        reference = timing
    }
}

guard let files = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
                                                              options: [.skipsHiddenFiles]) else {
    fail("Could not check the demo directory")
}
require(Set(files.map(\.lastPathComponent)) == expected, "Review unexpected demo files")
print("Checked \(expected.count) demo assets and \(frames) frames. Review visible text and imagery separately.")
