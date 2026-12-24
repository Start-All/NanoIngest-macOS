import SwiftUI
import NanoIngestCore

struct PreferencesView: View {
    @Binding var interfaceStyle: InterfaceStyle
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    @Environment(\.interfaceMotion) private var motion

    var body: some View {
        Form {
            if let issue = model.configurationIssue {
                Section {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    if state.preference != .data {
                        Button("管理数据…") { state.preferences(.data) }
                    }
                }
            }
            switch state.preference {
            case .general: GeneralSettings(interfaceStyle: $interfaceStyle)
            case .storage: StorageSettings()
            case .notifications: NotificationSettings()
            case .data: DataSettings()
            }
        }
        .formStyle(.grouped)
        .disabled(model.maintenanceTask != nil)
        .id(state.preference)
        .transition(motion.reduced ? .identity : .opacity)
        .animation(motion.feedback, value: state.preference)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    panePicker.pickerStyle(.segmented)
                    panePicker.pickerStyle(.menu).fixedSize()
                }
                .frame(maxWidth: 580)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                Divider()
            }
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }

    private var panePicker: some View {
        Picker("偏好设置", selection: $state.preference) {
            Text("通用").tag(PreferencePane.general)
            Text("存储与网络").tag(PreferencePane.storage)
            Text("通知").tag(PreferencePane.notifications)
            Text("数据").tag(PreferencePane.data)
        }
        .labelsHidden()
    }
}

private struct GeneralSettings: View {
    @Binding var interfaceStyle: InterfaceStyle
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "0.2.2"
        let build = info["CFBundleVersion"] as? String ?? "22"
        let prerelease = info["NanoIngestPrerelease"] as? String
        let suffix = prerelease.map { "-\($0)" } ?? ""
        return "NanoIngest \(version)\(suffix) (\(build))"
    }

    var body: some View {
        Section {
            HStack(spacing: 14) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 61, height: 61)
                    .accessibilityHidden(true)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        appInfo
                        Spacer()
                        revealButton
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        appInfo
                        revealButton
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.vertical, 5)
            Toggle(isOn: $interfaceStyle.usesNativeStyle) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("使用 macOS 原生样式")
                    Text("关闭后使用「雾蓝」样式。")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .accessibilityIdentifier("interfaceStyle")
            Toggle("登录时启动", isOn: Binding(get: { model.configuration.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                .disabled(model.configurationIssue != nil)
        }
        Section("设备与访问权限") {
            Toggle("接入相机时自动导入", isOn: $model.configuration.importOnConnect)
                .disabled(!model.canToggleAutomaticImport)
            LabeledContent("文件夹、网络和通知") {
                Button("帮助与权限") { state.sheet = .access }
            }
        }
        Section("诊断") {
            LabeledContent("本次启动后的处理情况") {
                Button("运行日志") { state.sheet = .activity }
            }
        }
    }

    private var appInfo: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(version).font(.title3.weight(.semibold))
            Text("关闭窗口后，NanoIngest 仍在菜单栏运行。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var revealButton: some View {
        Button("在访达中显示应用", action: model.revealApplication)
    }
}

private struct DataSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var resetting = false

    var body: some View {
        Section {
            if let issue = model.ledgerIssue {
                Label(issue, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            LabeledContent("导入账本") {
                Text(model.ledgerRecords.count == 1 ? String(localized: "1 条记录")
                     : String(localized: "\(model.ledgerRecords.count) 条记录")).monospacedDigit()
            }
            LabeledContent("本地待传区") {
                QueueAmount().monospacedDigit()
            }
            Button("打开应用数据文件夹", action: model.revealSupportFolder)
        }
        Section {
            HStack {
                Button("导出设置…", action: model.exportConfiguration)
                    .disabled(model.configurationIssue != nil)
                Button("导入设置…", action: model.importConfiguration)
                    .disabled(model.isWorking || model.readingLedger)
            }
        } header: {
            Text("备份与恢复")
        } footer: {
            Text("设置备份包含路径和访问书签，默认不含 Telegram 凭据。备份不包含素材或导入账本。")
        }
        Section {
            Button("重置 NanoIngest…", role: .destructive) { resetting = true }
                .disabled(model.isWorking || model.readingLedger)
                .alert("清空设置和导入账本？", isPresented: $resetting) {
                    Button("取消", role: .cancel) {}
                    Button("清空设置和导入账本", role: .destructive, action: model.resetToInitialState)
                } message: {
                    Text("将关闭登录项并永久移除所有规则和导入记录。所有素材都将保留，但待传文件不再自动补传，相机中的素材也可能再次导入。")
                }
        } header: {
            Text("重置")
        } footer: {
            Text("重置前请处理待传队列，并备份需要的设置和记录。")
        }
    }
}
