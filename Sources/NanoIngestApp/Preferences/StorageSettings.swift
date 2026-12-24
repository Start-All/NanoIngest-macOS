import SwiftUI
import NanoIngestCore

struct StorageSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @State private var address = ""
    @FocusState private var editingAddress: Bool

    private var isValid: Bool { address.isEmpty || SMBShare(address) != nil }

    var body: some View {
        Section {
            FileChoice(title: String(localized: "本地待传文件夹"), icon: "internaldrive",
                       folder: model.configuration.stagingFolder, hint: String(localized: "选择本地待传文件夹"),
                       choose: model.chooseStagingFolder)
                .disabled(!model.canChangeFolders)
            VStack(spacing: 8) {
                LabeledContent("本地待传区") {
                    QueueAmount().monospacedDigit()
                    Button("查看队列") { state.navigate(.queue) }
                }
                let limit = model.configuration.stagingLimitGB
                if limit > 0 {
                    ProgressView(value: min(Double(model.library.queuedBytes) / (Double(limit) * 1_000_000_000), 1))
                        .accessibilityLabel("本地待传区")
                }
            }
            TextField("暂存上限（GB，0 表示不限）",
                      value: Binding(get: { model.configuration.stagingLimitGB }, set: { model.configuration.stagingLimitGB = max(0, $0) }),
                      format: .number.grouping(.never))
                .disabled(!model.canChangeFolders)
            PermissionRow(title: String(localized: "写入权限"), check: model.stagingAccess) {
                Button("测试写入", action: model.testStagingFolder)
                    .disabled(model.isWorking || model.configurationIssue != nil)
            }
        } header: {
            Text("本地待传区")
        } footer: {
            Text("仅统计账本中等待补传的副本。请为系统和其他文件留出空间。")
        }

        Section {
            Toggle("需要时请求连接 SMB", isOn: Binding(
                get: { model.configuration.autoConnectSMB }, set: { model.setAutoConnectSMB($0) }
            ))
            TextField("SMB 地址", text: $address, prompt: Text(verbatim: "smb://nas.example/Media"))
                .focused($editingAddress)
                .onSubmit { saveAddress() }
                .onChange(of: editingAddress) { _, editing in if !editing { saveAddress() } }
                .onAppear { address = model.configuration.smbURL }
                .onChange(of: model.configuration.smbURL) { _, new in if !editingAddress { address = new } }
            if !isValid {
                Label("请先填写有效的 SMB 地址，例如 smb://nas.example/Media", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout)
            } else if model.configuration.smbURL != address {
                Button("保存地址", action: saveAddress)
            }
            if model.configuration.autoConnectSMB {
                TextField("Bonjour 服务名称", text: $model.configuration.bonjourServiceName,
                          prompt: Text("默认使用主机名"))
                PermissionRow(title: String(localized: "本地网络"), check: model.localNetworkAccess) {
                    Button("系统设置…", action: model.openLocalNetworkSettings)
                }
            }
            Button("现在连接") {
                saveAddress()
                model.connectSMB()
            }
            .disabled(SMBShare(address) == nil)
        } header: {
            Text("网络共享")
        } footer: {
            Text("只保存服务器和共享名称。请在访达中登录，地址中请勿填写账号或密码。自动连接会使用 Bonjour 发现服务。")
        }
        .disabled(model.configurationIssue != nil)
    }

    private func saveAddress() {
        guard isValid, model.configurationIssue == nil else { return }
        address = SMBShare(address)?.url.absoluteString ?? ""
        model.configuration.smbURL = address
    }
}
