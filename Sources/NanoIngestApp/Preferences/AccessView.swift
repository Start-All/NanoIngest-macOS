import SwiftUI
import NanoIngestCore

struct AccessView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Text("在相机上选择“文件传输”及“内置存储”，然后在访达中确认可以看到 DCIM。使用 NAS 时，请先在访达中连接共享文件夹。")
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("连接相机和存储设备").font(.title2.weight(.semibold))
                }
                Section("文件与文件夹") {
                    if model.configuration.profiles.count > 1 {
                        Picker("导入规则", selection: $selection) {
                            ForEach(model.configuration.profiles) { profile in
                                Text(profile.displayName).tag(Optional(profile.id))
                            }
                        }
                    }
                    if let current = model.configuration.profiles.first(where: { $0.id == selection }) ?? model.primaryProfile {
                        let access = model.ruleAccess[current.id]
                        PermissionRow(title: String(localized: "相机"), check: access?.source ?? .checking()) {
                            Button("测试读取") { model.testSourceAccess(for: current.id) }
                                .disabled(!current.source.authorizationFolder.isConfigured)
                        }
                        PermissionRow(title: String(localized: "目标文件夹"), check: access?.destination ?? .checking()) {
                            Button("测试写入") { model.testDestination(for: current.id) }
                                .disabled(!current.destination.isConfigured)
                        }
                    }
                    PermissionRow(title: String(localized: "本地待传区"), check: model.stagingAccess) {
                        Button("测试写入", action: model.testStagingFolder)
                    }
                    Button("打开文件与文件夹设置", action: model.openFilesAndFoldersSettings)
                }
                Section("系统服务") {
                    PermissionRow(title: String(localized: "本地网络"), check: model.localNetworkAccess) {
                        Button("系统设置…", action: model.openLocalNetworkSettings)
                    }
                    PermissionRow(title: String(localized: "通知"), check: model.notificationAccess) {
                        Button("系统设置…", action: model.openNotificationSettings)
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Button("重新检查", action: model.refreshPermissionStatus)
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(minWidth: 380, idealWidth: 548, maxWidth: 680,
               minHeight: 360, idealHeight: 636, maxHeight: 760)
        .onAppear {
            selection = model.primaryProfile?.id
            model.refreshPermissionStatus()
        }
        .modifier(ErrorAlert())
    }
}

struct PermissionRow<Actions: View>: View {
    let title: String
    let check: PermissionCheck
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: indicator.0).foregroundStyle(indicator.1)
                .frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(check.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            actions().fixedSize()
        }
    }

    private var indicator: (String, Color) {
        switch check.state {
        case .granted: return ("checkmark.circle.fill", .green)
        case .actionRequired: return ("exclamationmark.triangle.fill", .orange)
        case .checking: return ("ellipsis.circle", .secondary)
        case .notConfigured: return ("minus.circle", .secondary)
        case .unavailable: return ("power", .secondary)
        }
    }
}
