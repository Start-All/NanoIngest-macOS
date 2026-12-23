import Foundation

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: ICNSBuilder iconset-directory output.icns\n", stderr)
    exit(2)
}

let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let chunks: [(String, String)] = [
    ("icp4", "icon_16x16.png"),
    ("ic11", "icon_16x16@2x.png"),
    ("icp5", "icon_32x32.png"),
    ("ic12", "icon_32x32@2x.png"),
    ("ic07", "icon_128x128.png"),
    ("ic13", "icon_128x128@2x.png"),
    ("ic08", "icon_256x256.png"),
    ("ic14", "icon_256x256@2x.png"),
    ("ic09", "icon_512x512.png"),
    ("ic10", "icon_512x512@2x.png")
]

var body = Data()
for (type, filename) in chunks {
    let png = try Data(contentsOf: iconset.appendingPathComponent(filename))
    body.append(type.data(using: .ascii)!)
    appendUInt32(UInt32(png.count + 8), to: &body)
    body.append(png)
}

var result = Data("icns".utf8)
appendUInt32(UInt32(body.count + 8), to: &result)
result.append(body)
try result.write(to: output, options: .atomic)

private func appendUInt32(_ value: UInt32, to data: inout Data) {
    data.append(UInt8((value >> 24) & 0xFF))
    data.append(UInt8((value >> 16) & 0xFF))
    data.append(UInt8((value >> 8) & 0xFF))
    data.append(UInt8(value & 0xFF))
}
