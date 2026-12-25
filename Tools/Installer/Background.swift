import AppKit

// Finder supplies the title bar, both draggable icons and their localized names.
// Draw the artwork at one and two pixels per point in the same TIFF.
let canvas = NSSize(width: 660, height: 408)
let ink = NSColor(srgbRed: 0.063, green: 0.122, blue: 0.22, alpha: 1)
let title = NSFont.systemFont(ofSize: 33, weight: .semibold)

func centered(_ text: String, baseline: CGFloat, font: NSFont, color: NSColor) {
    let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    let typeset = CTLineCreateWithAttributedString(line)
    let x = (canvas.width - CTLineGetTypographicBounds(typeset, nil, nil, nil)) / 2
    let context = NSGraphicsContext.current!.cgContext
    context.textPosition = CGPoint(x: x, y: canvas.height - baseline)
    CTLineDraw(typeset, context)
}

func artwork(scale: Int) -> NSBitmapImageRep {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(canvas.width) * scale,
        pixelsHigh: Int(canvas.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    image.size = canvas
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let graphics = NSGraphicsContext(bitmapImageRep: image)!
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    let mist = NSGradient(starting: NSColor(srgbRed: 0.917, green: 0.955, blue: 1, alpha: 1),
                          ending: NSColor(srgbRed: 0.99, green: 0.995, blue: 1, alpha: 1))!
    mist.draw(in: CGRect(origin: .zero, size: canvas), angle: 20)
    let center = CGPoint(x: 182, y: canvas.height - 236)
    let blue = NSColor(srgbRed: 0.39, green: 0.67, blue: 1, alpha: 1)
    let glow = NSGradient(colors: [blue.withAlphaComponent(0.32), blue.withAlphaComponent(0.11),
                                   blue.withAlphaComponent(0)])!
    glow.draw(fromCenter: center, radius: 0, toCenter: center, radius: 159, options: [])

    centered("Install NanoIngest", baseline: 93, font: title, color: ink)
    centered("Drag to Applications", baseline: 124, font: .systemFont(ofSize: 16),
             color: NSColor(srgbRed: 0.295, green: 0.36, blue: 0.445, alpha: 1))

    // A single loop and a slightly tapered tail, in top-left Finder coordinates.
    context.translateBy(x: 0, y: canvas.height)
    context.scaleBy(x: 1, y: -1)
    context.setFillColor(ink.cgColor)
    context.move(to: CGPoint(x: 262.5, y: 242.3))
    func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        context.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1),
                         control2: CGPoint(x: x2, y: y2))
    }
    curve(280, 256, 311, 257, 329, 237)
    curve(341, 223, 336, 211, 324, 213)
    curve(308, 215, 301, 246, 328, 251)
    curve(346, 255, 367, 247, 385, 241)
    curve(387, 240, 386, 237, 384, 237.5)
    curve(364, 244, 345, 251, 329, 247.5)
    curve(306, 243, 312, 218, 325, 216.5)
    curve(334, 215.5, 336, 224, 326, 235)
    curve(310, 253, 281, 253, 264, 240)
    curve(262.5, 239, 261, 241, 262.5, 242.3)
    context.fillPath()
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setStrokeColor(ink.cgColor)
    context.setLineWidth(3.8)
    context.move(to: CGPoint(x: 371.5, y: 234.5))
    context.addLine(to: CGPoint(x: 385.5, y: 239))
    context.addLine(to: CGPoint(x: 377.5, y: 251.5))
    context.strokePath()
    return image
}

let layers = [artwork(scale: 1), artwork(scale: 2)]
let tiff = NSBitmapImageRep.tiffRepresentationOfImageReps(in: layers, using: .lzw, factor: 1)!
try tiff.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
