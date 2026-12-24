import AppKit
import SwiftUI
import NanoIngestCore

@main
struct NanoIngestApplication: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        let _ = delegate.install(openWindow)
        if #available(macOS 15.0, *) {
            Window("NanoIngest", id: "imports") {
                ImportWindow()
                    .environmentObject(model)
                    .environmentObject(delegate.library)
            }
            .windowToolbarStyle(.unified)
            .windowResizability(.contentMinSize)
            .defaultWindowPlacement { _, context in
                let size = ImportWindowLayout.initialSize(in: context.defaultDisplay.visibleRect.size)
                return WindowPlacement(nil, size: size)
            }
            .restorationBehavior(.disabled)
            .defaultLaunchBehavior(delegate.showAtLaunch ? .presented : .suppressed)
            .commands {
                SidebarCommands()
                CommandGroup(after: .newItem) {
                    Button("概览") { delegate.library.navigate(.monitor); delegate.show() }.keyboardShortcut("1")
                    Button("导入账本") { delegate.library.navigate(.history); delegate.show() }.keyboardShortcut("2")
                    Button("待传队列") { delegate.library.navigate(.queue); delegate.show() }.keyboardShortcut("3")
                    Button("导入规则") { delegate.library.navigate(.rules); delegate.show() }.keyboardShortcut("4")
                    Button("立即检查已挂载设备", action: model.scanNow)
                        .disabled(!model.canScan)
                    Button(model.pendingAction, action: model.retryStagingNow)
                        .disabled(!model.canResume)
                }
                CommandGroup(replacing: .appSettings) {
                    Button("偏好设置…") {
                        delegate.library.preferences(.general)
                        delegate.show()
                    }.keyboardShortcut(",")
                }
                CommandGroup(replacing: .help) {
                    Button("检查访问权限…") {
                        delegate.library.sheet = .access
                        delegate.show()
                    }
                }
            }
        }

        MenuBarExtra("NanoIngest", systemImage: model.statusSymbol) {
            IngestMenu(show: delegate.show)
                .environmentObject(model)
                .environmentObject(delegate.library)
        }

    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let library = LibraryState()
    private var action: OpenWindowAction?
    private var legacyWindow: NSWindow?
    private let safeMode = ProcessInfo.processInfo.environment["NANOINGEST_SAFE_MODE"] == "1"

    lazy var showAtLaunch: Bool = {
        let model = AppModel.shared
        if ProcessInfo.processInfo.environment["NANOINGEST_SHOW_WINDOW"] == "1" { return true }
        return !safeMode && (model.configurationIssue != nil ||
            (model.needsPairing && !model.configuration.launchAtLogin))
    }()

    func install(_ action: OpenWindowAction) { self.action = action }

    func show() {
        NSApplication.shared.activate()
        if #available(macOS 15.0, *) {
            action?(id: "imports")
        } else {
            // Sonoma has no defaultLaunchBehavior. Keep background launches silent.
            if legacyWindow == nil {
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: ImportWindowLayout.preferred),
                                      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                      backing: .buffered, defer: false)
                let root = ImportWindow(legacyTitleVisibility: { [weak window] in
                    window?.titleVisibility = $0
                })
                .environmentObject(AppModel.shared)
                .environmentObject(library)
                window.contentViewController = NSHostingController(rootView: root)
                window.title = library.screen.title
                window.toolbarStyle = .unified
                window.isReleasedWhenClosed = false
                let available = (window.screen ?? NSScreen.main)?.visibleFrame.size
                window.setContentSize(available.map { ImportWindowLayout.initialSize(in: $0) }
                                      ?? ImportWindowLayout.preferred)
                window.contentMinSize = ImportWindowLayout.minimum
                window.center()
                window.setFrameAutosaveName("NanoIngestImports")
                legacyWindow = window
            }
            legacyWindow?.makeKeyAndOrderFront(nil)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !safeMode { AppModel.shared.start() }
        if #unavailable(macOS 15.0) {
            if showAtLaunch { DispatchQueue.main.async { self.show() } }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !safeMode { AppModel.shared.applicationBecameActive() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let model = AppModel.shared
        guard model.hasPendingWork else {
            return canQuit(model) ? .terminateNow : .terminateCancel
        }
        Task {
            await model.waitForPendingWork()
            sender.reply(toApplicationShouldTerminate: canQuit(model))
        }
        return .terminateLater
    }

    private func canQuit(_ model: AppModel) -> Bool {
        do {
            try model.flushSettings()
            return true
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "最近的设置尚未保存")
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: String(localized: "取消"))
            alert.addButton(withTitle: String(localized: "仍然退出"))
            return alert.runModal() == .alertSecondButtonReturn
        }
    }

    func applicationWillTerminate(_ notification: Notification) { AppModel.shared.stopMonitoring() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
