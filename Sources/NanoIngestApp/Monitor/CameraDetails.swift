import SwiftUI
import NanoIngestCore

struct CameraDetails: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    let id: UUID

    var body: some View {
        if let profile = model.configuration.profiles.first(where: { $0.id == id }) {
            let volume = model.attached(to: profile)
            let access = model.ruleAccess[id]
            Form {
                Section {
                    HStack(spacing: 16) {
                        Image(systemName: "camera.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.largeTitle).imageScale(.large).foregroundStyle(.tint)
                            .frame(width: 44, height: 44).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(profile.displayName).font(.title2.weight(.semibold))
                                .lineLimit(2).truncationMode(.middle).help(profile.displayName)
                            Text(volume != nil ? String(localized: "已连接") : String(localized: "未连接"))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("编辑规则") { state.editRule(id) }.fixedSize()
                    }.padding(.vertical, 6)
                    if let volume {
                        LabeledContent("卷名称", value: volume.volumeName)
                        if !volume.deviceModel.isEmpty { LabeledContent("型号", value: volume.deviceModel) }
                        if !volume.deviceProtocol.isEmpty { LabeledContent("连接方式", value: volume.deviceProtocol) }
                    }
                }
                Section("文件夹") {
                    PermissionRow(title: profile.source.authorizationFolder.displayPath,
                                  check: access?.source ?? .checking()) {
                        Button("测试读取") { model.testSourceAccess(for: id) }
                    }
                    PermissionRow(title: profile.destination.displayPath,
                                  check: access?.destination ?? .checking()) {
                        Button("测试写入") { model.testDestination(for: id) }.disabled(!profile.destination.isConfigured)
                    }
                }
                Section("导入方式") {
                    LabeledContent("自动导入", value: profile.enabled && profile.isPaired && model.configuration.importOnConnect ? String(localized: "已开启") : String(localized: "已停用"))
                    LabeledContent("工作方式", value: profile.transferMode.displayName)
                    LabeledContent("完整性校验", value: profile.verificationDescription)
                    LabeledContent("相机原件", value: profile.canDeleteOriginals
                                   ? String(localized: "直传校验通过后删除") : String(localized: "保留原件"))
                }
            }
            .formStyle(.grouped)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Spacer()
                    Button("立即检查", systemImage: "arrow.clockwise", action: model.scanNow)
                        .disabled(!model.canScan).help("立即检查已挂载设备")
                    Button("检查访问权限…", systemImage: "checkmark.shield") { state.sheet = .access }
                        .help("检查访问权限…")
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(.bar)
                .overlay(alignment: .top) { Divider() }
            }
        }
    }
}
