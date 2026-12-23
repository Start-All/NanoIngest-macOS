import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Renders only the app's own view hierarchy. No screen recording or desktop capture.
@main
@MainActor
struct RenderDemo {
    static func main() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["NANOINGEST_DATA_DIR"], !path.isEmpty,
              try FileManager.default.contentsOfDirectory(atPath: path).isEmpty
        else { fatalError("Expected an empty data directory") }
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let language = CommandLine.arguments[2]
        let english = language == "en"
        precondition(String(localized: "快速设置") == (english ? "Quick Setup" : "快速设置"))
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .aqua)
        let model = AppModel(preview: .init())
        let rect = NSRect(x: 0, y: 0, width: 980, height: 806)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = app.appearance

        func scene(_ tab: String, caption: String) {
            // The heading identifies the simulation even when a frame is shared on its own.
            let view = VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "externaldrive.badge.icloud")
                        .font(.system(size: 19, weight: .medium))
                    Text("NanoIngest").font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Text(caption).font(.system(size: 14, weight: .medium))
                    Text(english ? "Sample data" : "模拟数据")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(.white.opacity(0.16), in: Capsule())
                }
                .padding(.horizontal, 20)
                .frame(height: 48)
                .foregroundStyle(.white)
                .background(Color(red: 0.09, green: 0.2, blue: 0.32))
                ContentView(demoSection: tab)
                    .environmentObject(model)
                    .environment(\.controlActiveState, .key)
                    .transaction { $0.disablesAnimations = true }
            }
                .environment(\.locale, Locale(identifier: language))
                .environment(\.colorScheme, .light)
                .frame(width: rect.width, height: rect.height)
                .background(Color(nsColor: .windowBackgroundColor))
            let host = NSHostingView(rootView: view)
            host.frame = rect
            window.contentView = host
        }

        func capture() -> CGImage {
            let host = window.contentView!
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!
            host.cacheDisplay(in: rect, to: bitmap)
            return bitmap.cgImage!
        }

        func save(_ name: String, _ image: CGImage) {
            let target = output.appendingPathComponent("\(name)-\(language).png")
            let png = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(png, image, nil)
            precondition(CGImageDestinationFinalize(png))
        }

        model.loadSample(online: true, progressPercent: nil, queued: 0)
        scene("quickSetup", caption: english ? "Camera and NAS folders" : "相机与 NAS 目录")
        save("setup", capture())
        if environment["CHECK_LAYOUT"] == "1" {
            model.loadSample(online: false, progressPercent: nil, queued: 2)
            for tab in ["ledger", "permissions", "profiles", "storage", "general", "help"] {
                if tab == "profiles" { model.configuration.interfaceMode = .advanced }
                scene(tab, caption: tab)
                save("check-" + tab, capture())
            }
            model.configuration.interfaceMode = .simple
        }
        let timeline: [(queued: Int, percent: Int?, seconds: Double)] = [
            (2, nil, 2.8),
            (2, 10, 0.45), (2, 38, 0.45), (2, 67, 0.45), (2, 95, 0.45),
            (1, 12, 0.45), (1, 42, 0.45), (1, 72, 0.45), (1, 96, 0.45),
            (0, nil, 3.2)
        ]
        let url = output.appendingPathComponent("offline-\(language).gif")
        let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, timeline.count, nil)!
        CGImageDestinationSetProperties(gif, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
        ] as CFDictionary)
        for frame in timeline {
            model.loadSample(online: frame.percent != nil || frame.queued == 0,
                             progressPercent: frame.percent, queued: frame.queued)
            let caption: String
            if frame.percent != nil {
                caption = english ? "2 / 3    Share online · resuming" : "2 / 3    NAS 已连接，自动补传"
            } else if frame.queued > 0 {
                caption = english ? "1 / 3    NAS offline · two clips queued" : "1 / 3    NAS 离线，两段素材待传"
            } else {
                caption = english ? "3 / 3    All three clips imported" : "3 / 3    三段素材全部导入"
            }
            scene("overview", caption: caption)
            let image = capture()
            if frame.percent == 67 { save("overview", image) }
            let context = CGContext(data: nil, width: Int(rect.width), height: Int(rect.height),
                                    bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.interpolationQuality = .high
            context.draw(image, in: rect)
            CGImageDestinationAddImage(gif, context.makeImage()!, [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: frame.seconds]
            ] as CFDictionary)
        }
        precondition(CGImageDestinationFinalize(gif))
        print("Rendered \(language) with sample data only.")
    }
}
