import AppKit
import NanoIngestCore
import SwiftUI

@main
struct NanoIngestApplication: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra("NanoIngest", systemImage: menuBarIcon) {
            MenuBarContent()
                .environmentObject(model)
        }

        Settings {
            ContentView()
                .environmentObject(model)
                .frame(width: 980, height: 680)
        }
    }

    private var menuBarIcon: String {
        model.isWorking
            ? "arrow.triangle.2.circlepath"
            : "externaldrive.badge.icloud"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var qaWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["NANOINGEST_SAFE_MODE"] != "1" {
            AppModel.shared.start()
        }
        if ProcessInfo.processInfo.environment["NANOINGEST_SHOW_WINDOW"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let controller = NSHostingController(
                    rootView: ContentView()
                        .environmentObject(AppModel.shared)
                )
                let window = NSWindow(contentViewController: controller)
                window.title = "NanoIngest"
                window.setContentSize(NSSize(width: 980, height: 680))
                window.minSize = NSSize(width: 900, height: 620)
                window.center()
                self.qaWindow = window
                NSApplication.shared.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["NANOINGEST_SAFE_MODE"] != "1" {
            AppModel.shared.applicationBecameActive()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(
        _ sender: NSApplication
    ) -> Bool {
        false
    }
}

private struct MenuBarContent: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Text(model.statusText)
            .font(.headline)
        Text(model.detailText)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        if let progress = model.progress, progress.totalBytes > 0 {
            ProgressView(
                value: Double(progress.completedBytes),
                total: Double(progress.totalBytes)
            )
        }
        Divider()
        SettingsLink {
            Text("打开 NanoIngest")
        }
        if !model.hasRequiredFullDiskAccess {
            Button("打开完全磁盘访问设置") {
                model.openFullDiskAccessSettings()
            }
        }
        Button("立即检查已挂载设备") {
            model.scanNow()
        }
        .disabled(!model.hasRequiredFullDiskAccess)
        Divider()
        Button("退出") {
            model.quit()
        }
    }
}
