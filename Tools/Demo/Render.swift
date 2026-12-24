import AppKit
import NanoIngestCore
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// Render just the content and AppKit frame owned by this process. No display,
/// other window, camera, library, mounted disk or user preference is captured.
@MainActor
private final class SampleWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

@main
@MainActor
struct RenderImports {
    /// Snapshot the same content in an opaque host. Window-server glass is
    /// deliberately absent from cacheDisplay when the window is offscreen.
    private static func exportPane<Content: View>(_ view: Content, rect: CGRect, frame: NSView,
                                                  bitmap: NSBitmapImageRep, model: AppModel,
                                                  state: LibraryState, language: String, dark: Bool,
                                                  classicSidebar: Bool = false) {
        guard rect.width > 0, rect.height > 0 else { return }
        let pane = view
            .environmentObject(model)
            .environmentObject(state)
            .environment(\.locale, Locale(identifier: language))
            .environment(\.controlActiveState, .key)
            .environment(\.colorScheme, dark ? .dark : .light)
            .frame(width: rect.width, height: rect.height)
            .background(Color(nsColor: classicSidebar ? .textBackgroundColor : .windowBackgroundColor))
            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: classicSidebar ? 18 : 0))
            .transaction { $0.disablesAnimations = true }
        let content = NSHostingView(rootView: pane)
        let holder = SampleWindow(contentRect: CGRect(origin: .zero, size: rect.size), styleMask: .borderless,
                                  backing: .buffered, defer: false)
        holder.contentView = content
        holder.isReleasedWhenClosed = false
        holder.appearance = frame.window?.appearance
        holder.setFrameOrigin(NSPoint(x: -8000, y: -8000))
        holder.alphaValue = 0
        holder.orderFrontRegardless()
        defer { holder.close() }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.11))
        // A source-list selection normally uses window-server vibrancy, which
        // cacheDisplay cannot capture. Use the opaque AppKit selection only here.
        func prepare(_ view: NSView) {
            if let table = view as? NSOutlineView {
                table.selectionHighlightStyle = .regular
            }
            if let effect = view as? NSVisualEffectView {
                effect.blendingMode = .withinWindow
                effect.state = .active
            }
            view.subviews.forEach(prepare)
        }
        content.layoutSubtreeIfNeeded()
        prepare(content)
        // Changing the selection style can invalidate the outline's hosted
        // cells. Let AppKit finish replacing them before caching the pane.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        guard let layer = content.bitmapImageRepForCachingDisplay(in: content.bounds),
              let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        content.cacheDisplay(in: content.bounds, to: layer)
        if let image = layer.cgImage {
            graphics.cgContext.draw(image, in: rect)
        }
    }

    static func main() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["NANOINGEST_DATA_DIR"], !path.isEmpty,
              try FileManager.default.contentsOfDirectory(atPath: path).isEmpty
        else { fatalError("Use an empty sample directory") }
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let language = CommandLine.arguments[2]
        let english = language == "en"
        precondition(String(localized: "导入账本") == (english ? "Import Ledger" : "导入账本"))
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let dark = env["DARK_MODE"] == "1"
        let style = InterfaceStyle(rawValue: env["DEMO_STYLE"] ?? "") ?? .native
        // Keep the demo independent of the user's saved appearance.
        let defaults = UserDefaults(suiteName: "NanoIngest.Demo." + UUID().uuidString)!
        defaults.register(defaults: [InterfaceStyle.storageKey: style.rawValue])
        app.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        func capture(_ scene: String, percent: Int? = nil, pending: Int = 0) -> CGImage {
            let (model, state) = Samples.library(scene, percent: percent, pending: pending)
            precondition(model.showsTransfer == (percent != nil))
            precondition(model.library.queued.count == pending)
            if ["offline", "resume", "resumeCheck", "complete"].contains(scene) {
                precondition(!model.mountedVolumes.contains { !$0.isNetwork })
                precondition(model.library.queuedBytes == [0, 1_480_000_000, 2_350_000_000][pending])
                if scene != "offline" { precondition(model.statistics.verified == 2 - pending) }
            }
            let sampleLabel = english ? "Sample data" : "模拟数据"
            let root = SampleContent(scene: scene, sampleLabel: sampleLabel)
                .defaultAppStorage(defaults)
                .environmentObject(model)
                .environmentObject(state)
                .environment(\.controlActiveState, .key)
                .environment(\.locale, Locale(identifier: language))
                .environment(\.colorScheme, dark ? .dark : .light)
                .transaction { $0.disablesAnimations = true }
            let host = NSHostingController(rootView: root)
            let window = SampleWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.toolbarStyle = .unified
            if #unavailable(macOS 15) {
                window.titleVisibility = style == .classic ? .hidden : .visible
            }
            window.title = state.screen.displayTitle(transferring: model.showsTransfer)
            window.appearance = app.appearance
            let width = Double(env["DEMO_WIDTH"] ?? "") ?? (state.inspector ? 1312 : 1120)
            let height = Double(env["DEMO_HEIGHT"] ?? "") ?? (state.inspector ? 764 : 744)
            let fitted = scene == "access"
            window.setContentSize(fitted ? host.view.fittingSize : CGSize(width: width, height: height))
            window.isReleasedWhenClosed = false
            window.setFrameOrigin(NSPoint(x: -8000, y: -8000))
            window.alphaValue = 0
            window.orderFrontRegardless()
            defer { window.close() }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.34))

            if style == .native { window.subtitle = sampleLabel }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
            let surface = window.contentView!.superview!
            surface.layoutSubtreeIfNeeded()
            surface.displayIfNeeded()
            let rect = surface.bounds
            let bitmap = surface.bitmapImageRepForCachingDisplay(in: rect)!
            surface.cacheDisplay(in: rect, to: bitmap)
            // On macOS 26 the floating panes are separate glass surfaces. Draw
            // their actual views once more in an opaque, offscreen host.
            if #available(macOS 26, *) {
                func snapshot(_ parent: NSView) {
                    if let split = parent as? NSSplitView {
                        for view in split.arrangedSubviews where !split.isSubviewCollapsed(view) {
                            let pane = view.convert(view.bounds, to: surface).intersection(window.contentLayoutRect)
                            if pane.minX == 0 && pane.width < 320 {
                                exportPane(WorkspaceSidebar().environment(\.interfaceStyle, style),
                                           rect: pane, frame: surface, bitmap: bitmap, model: model,
                                           state: state, language: language, dark: dark, classicSidebar: style == .classic)
                            } else if pane.maxX > rect.width - 30 && pane.width < 450 && state.inspector,
                                      let file = model.ledgerRecords.first(where: { state.selected.contains(.file($0.id)) }) {
                                exportPane(ImportInspector(file: file, count: 1), rect: pane, frame: surface,
                                           bitmap: bitmap, model: model, state: state, language: language, dark: dark)
                            }
                        }
                    }
                    parent.subviews.forEach(snapshot)
                }
                snapshot(host.view)
            }
            // Offscreen windows can leave transparent material at a pane
            // boundary. Back the entire frame with the native canvas color.
            let image = bitmap.cgImage!
            let canvas = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                   bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            canvas.setFillColor(NSColor.textBackgroundColor.cgColor)
            canvas.fill(bounds)
            canvas.draw(image, in: bounds)
            return canvas.makeImage()!
        }

        func save(_ name: String, _ image: CGImage) {
            let url = output.appendingPathComponent("\(name)-\(language).png")
            let png = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(png, image, nil)
            precondition(CGImageDestinationFinalize(png))
        }

        if let selection = env["DEMO_VIEWS"] {
            for scene in selection.split(separator: ",").map(String.init) {
                precondition(!scene.isEmpty && scene.allSatisfy { $0.isASCII && $0.isLetter })
                let moving = ["direct", "resume", "resumeCheck", "staging", "verify", "queueTransfer", "queueInspector"].contains(scene)
                let queued = ["direct", "verify", "resume", "resumeCheck", "offline", "storage", "inspector",
                              "queue", "queueTransfer", "queueInspector"].contains(scene)
                save(scene, capture(scene, percent: moving ? 67 : nil, pending: queued ? 2 : 0))
            }
        } else {
            save("setup", capture("setup"))
            save("overview", capture("idle"))
            save("transfer", capture("direct", percent: 67, pending: 2))
            save("ledger", capture("inspector", pending: 2))
            var timeline: [(String, Int, Int?, Double)] = [("offline", 2, nil, 2.6)]
            for pending in [2, 1] {
                for value in [8, 16, 24, 32, 41, 49, 58, 67, 76, 85, 94, 100] {
                    timeline.append(("resume", pending, value, 0.2))
                }
                for value in [14, 31, 48, 67, 84, 98] {
                    timeline.append(("resumeCheck", pending, value, 0.25))
                }
            }
            timeline.append(("complete", 0, nil, 3))
            let url = output.appendingPathComponent("offline-\(language).gif")
            let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, timeline.count, nil)!
            CGImageDestinationSetProperties(gif, [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
            ] as CFDictionary)
            for (scene, queued, progress, seconds) in timeline {
                autoreleasepool {
                    let image = capture(scene, percent: progress, pending: queued)
                    let w = 1120, h = Int((Double(image.height) * Double(w) / Double(image.width)).rounded())
                    let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
                    context.interpolationQuality = .high
                    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                    CGImageDestinationAddImage(gif, context.makeImage()!, [
                        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: seconds]
                    ] as CFDictionary)
                }
            }
            precondition(CGImageDestinationFinalize(gif))
        }
        let after = try FileManager.default.contentsOfDirectory(atPath: path)
        precondition(after.isEmpty)
        print("Rendered \(language) with sample data only.")
    }
}
