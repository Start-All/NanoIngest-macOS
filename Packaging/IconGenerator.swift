import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: IconGenerator output.png\n", stderr)
    exit(2)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()

let bounds = NSRect(origin: .zero, size: size)
let background = NSBezierPath(
    roundedRect: bounds.insetBy(dx: 42, dy: 42),
    xRadius: 220,
    yRadius: 220
)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.08, green: 0.25, blue: 0.67, alpha: 1),
    NSColor(calibratedRed: 0.05, green: 0.72, blue: 0.82, alpha: 1)
])!
gradient.draw(in: background, angle: -50)

let glow = NSBezierPath(ovalIn: NSRect(x: 520, y: 500, width: 500, height: 500))
NSColor.white.withAlphaComponent(0.12).setFill()
glow.fill()

let driveRect = NSRect(x: 224, y: 246, width: 576, height: 500)
let drive = NSBezierPath(
    roundedRect: driveRect,
    xRadius: 96,
    yRadius: 96
)
NSColor.white.withAlphaComponent(0.96).setFill()
drive.fill()

let slot = NSBezierPath(
    roundedRect: NSRect(x: 312, y: 616, width: 400, height: 34),
    xRadius: 17,
    yRadius: 17
)
NSColor(calibratedWhite: 0.15, alpha: 0.16).setFill()
slot.fill()

let reelCenter = NSPoint(x: 512, y: 465)
let reel = NSBezierPath(ovalIn: NSRect(x: 382, y: 335, width: 260, height: 260))
NSColor(calibratedRed: 0.08, green: 0.34, blue: 0.72, alpha: 1).setFill()
reel.fill()

for angle in stride(from: 0.0, to: 360.0, by: 120.0) {
    let radians = angle * .pi / 180
    let center = NSPoint(
        x: reelCenter.x + CGFloat(cos(radians)) * 68,
        y: reelCenter.y + CGFloat(sin(radians)) * 68
    )
    let hole = NSBezierPath(
        ovalIn: NSRect(x: center.x - 34, y: center.y - 34, width: 68, height: 68)
    )
    NSColor.white.withAlphaComponent(0.95).setFill()
    hole.fill()
}

let centerHole = NSBezierPath(
    ovalIn: NSRect(x: reelCenter.x - 24, y: reelCenter.y - 24, width: 48, height: 48)
)
NSColor.white.setFill()
centerHole.fill()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Unable to render icon\n", stderr)
    exit(1)
}
try png.write(to: outputURL, options: .atomic)
