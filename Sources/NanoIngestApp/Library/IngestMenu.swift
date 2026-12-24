import SwiftUI
import NanoIngestCore

/// Use a native status menu so it navigates, dismisses and responds to
/// keyboard input in the same way as other menu-bar utilities.
struct IngestMenu: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    let show: () -> Void

    var body: some View {
        Text(model.menuStatus)
        if let progress = model.progress {
            Text(progress.filename + "  " + progress.displayedFraction.formatted(.percent.precision(.fractionLength(0))))
        } else if !model.library.queued.isEmpty {
            Text(String(localized: "本地待传区已用 \(FileSize.text(model.library.queuedBytes))"))
        }
        if model.waitingForEject != nil {
            Button("取消弹出", action: model.cancelEject)
        }

        Divider()
        Button(model.needsPairing ? String(localized: "打开 NanoIngest") : String(localized: "显示概览")) {
            state.navigate(.monitor)
            show()
        }
        .keyboardShortcut("1")

        Toggle("接入相机时自动导入", isOn: $model.configuration.importOnConnect)
            .disabled(!model.canToggleAutomaticImport)

        if !model.library.recent.isEmpty {
            Menu("最近文件") {
                ForEach(model.library.recent) { item in
                    Button(item.name + " — " + item.statusName) { model.reveal(item) }
                }
            }
        }
        if !model.library.queued.isEmpty {
            Button("查看待传文件") {
                state.show(.staged)
                show()
            }
            Button(model.pendingAction, action: model.retryStagingNow)
                .disabled(!model.canResume)
        }
        Button("立即检查已挂载设备", action: model.scanNow)
            .keyboardShortcut("r")
            .disabled(!model.canScan)
        Divider()
        Button("检查访问权限…") {
            state.sheet = .access
            show()
        }
        Button("运行日志") {
            state.navigate(.activity)
            show()
        }
        Button("偏好设置…") {
            state.preferences(.general)
            show()
        }
        .keyboardShortcut(",")
        Divider()
        Button(model.isWorking ? String(localized: "完成后退出 NanoIngest") : String(localized: "退出 NanoIngest"),
               action: model.quit)
            .keyboardShortcut("q")
    }
}
