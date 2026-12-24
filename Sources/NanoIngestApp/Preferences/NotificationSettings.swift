import SwiftUI
import NanoIngestCore

struct NotificationSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmRemove = false
    private var telegram: Binding<TelegramSettings> { $model.configuration.telegram }
    private var canTest: Bool {
        let account = model.configuration.telegram
        return !account.botToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !account.chatID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func credential(_ key: WritableKeyPath<TelegramSettings, String>) -> Binding<String> {
        Binding(get: { model.configuration.telegram[keyPath: key] },
                set: { model.updateTelegramCredential(key, to: $0) })
    }

    var body: some View {
        Section("macOS") {
            Toggle("允许系统通知", isOn: Binding(
                get: { model.configuration.notificationsEnabled }, set: { model.setNotificationsEnabled($0) }
            ))
            PermissionRow(title: String(localized: "通知权限"), check: model.notificationAccess) {
                Button("系统设置…", action: model.openNotificationSettings)
            }
        }
        .disabled(model.configurationIssue != nil)

        Section {
            Toggle("发送 Telegram 通知", isOn: telegram.enabled)
            SecureField("Bot Token", text: credential(\.botToken))
            SecureField("Chat ID", text: credential(\.chatID))
            let test = Button("发送测试消息", action: model.testTelegram).disabled(!canTest)
            let remove = Button("移除 Token", role: .destructive) { confirmRemove = true }
                .disabled(model.configuration.telegram.botToken.isEmpty)
            let status = Text(model.telegramStatusText).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack {
                    test
                    status
                    Spacer()
                    remove
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        test
                        Spacer()
                        remove
                    }
                    status
                }
            }
            .alert("移除机器人令牌？", isPresented: $confirmRemove) {
                Button("取消", role: .cancel) {}
                Button("移除 Token", role: .destructive, action: model.clearTelegramToken)
            } message: {
                Text("这会关闭 Telegram 通知，不会撤销机器人令牌。")
            }
        } header: {
            Text(verbatim: "Telegram")
        } footer: {
            Text("令牌和聊天 ID 以明文保存在本机配置中。修改任一项会关闭自动发送。请先核对收件人并发送测试消息，再开启通知。通知可能包含设备名、规则名、日期、文件名和错误信息。")
        }
        .disabled(model.configurationIssue != nil)
        if model.configuration.telegram.enabled {
            Section("Telegram 通知内容") {
                Toggle("设备已连接", isOn: telegram.notifyOnDeviceConnected)
                Toggle("开始传输", isOn: telegram.notifyOnStart)
                Toggle("导入完成", isOn: telegram.notifyOnSuccess)
                Toggle("本地暂存", isOn: telegram.notifyOnStaged)
                Toggle("传输失败", isOn: telegram.notifyOnFailure)
                Toggle("补传", isOn: telegram.notifyOnStagingFlush)
                Toggle("设备已安全弹出", isOn: telegram.notifyOnSafeEject)
            }
            .disabled(model.configurationIssue != nil)
        }
    }
}
