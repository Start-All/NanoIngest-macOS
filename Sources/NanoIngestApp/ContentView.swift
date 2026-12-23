import NanoIngestCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: SidebarSection? = .overview

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $selection) { section in
                Label(section.title, systemImage: section.icon)
                    .tag(section)
            }
            .navigationTitle("NanoIngest")
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            switch selection ?? .overview {
            case .overview:
                OverviewView()
            case .profiles:
                ProfilesView()
            case .storage:
                StorageView()
            case .history:
                HistoryView()
            case .general:
                GeneralSettingsView()
            case .help:
                SetupGuideView()
            }
        }
        .alert(
            "NanoIngest",
            isPresented: Binding(
                get: { model.presentedError != nil },
                set: { if !$0 { model.presentedError = nil } }
            )
        ) {
            Button("好") {
                model.presentedError = nil
            }
        } message: {
            Text(model.presentedError ?? "")
        }
    }
}

private enum SidebarSection: String, CaseIterable, Identifiable {
    case overview
    case profiles
    case storage
    case history
    case general
    case help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "状态"
        case .profiles: return "导入规则"
        case .storage: return "存储与 NAS"
        case .history: return "历史记录"
        case .general: return "应用设置"
        case .help: return "连接说明"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.50percent"
        case .profiles: return "slider.horizontal.3"
        case .storage: return "externaldrive.connected.to.line.below"
        case .history: return "clock.arrow.circlepath"
        case .general: return "gearshape"
        case .help: return "questionmark.circle"
        }
    }
}

private struct OverviewView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(
                    title: "状态",
                    subtitle: "事件驱动运行；空闲时不会扫描磁盘或 NAS。"
                )

                GroupBox {
                    HStack(spacing: 16) {
                        Image(systemName: model.isWorking
                              ? "arrow.triangle.2.circlepath"
                              : "checkmark.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(model.isWorking ? .blue : .green)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.statusText)
                                .font(.title3.weight(.semibold))
                            Text(model.detailText)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("立即检查") {
                            model.scanNow()
                        }
                        .controlSize(.large)
                    }
                    .padding(4)

                    if let progress = model.progress, progress.totalBytes > 0 {
                        Divider()
                            .padding(.vertical, 8)
                        ProgressView(
                            value: Double(progress.completedBytes),
                            total: Double(progress.totalBytes)
                        ) {
                            Text(progress.filename)
                        } currentValueLabel: {
                            Text(progressLabel(progress))
                        }
                    }
                }

                HStack(alignment: .top, spacing: 16) {
                    MetricCard(
                        title: "启用的规则",
                        value: "\(model.configuration.profiles.filter(\.enabled).count)",
                        icon: "slider.horizontal.3"
                    )
                    MetricCard(
                        title: "已挂载卷",
                        value: "\(model.mountedVolumes.count)",
                        icon: "externaldrive"
                    )
                    MetricCard(
                        title: "待传记录",
                        value: "\(model.history.filter { $0.status == .staged }.count)",
                        icon: "tray.and.arrow.up"
                    )
                }

                GroupBox("最近活动") {
                    if model.history.isEmpty {
                        ContentUnavailableView(
                            "还没有传输记录",
                            systemImage: "film.stack",
                            description: Text("完成首个导入后会显示在这里。")
                        )
                        .frame(maxWidth: .infinity, minHeight: 140)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(model.history.prefix(6)) { event in
                                HistoryRow(event: event)
                                if event.id != model.history.prefix(6).last?.id {
                                    Divider()
                                }
                            }
                        }
                    }
                }

                GroupBox("当前挂载") {
                    if model.mountedVolumes.isEmpty {
                        Text("没有检测到可见卷")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(model.mountedVolumes) { volume in
                                HStack {
                                    Image(systemName: volume.isNetwork
                                          ? "network"
                                          : "externaldrive")
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading) {
                                        Text(volume.volumeName.isEmpty
                                             ? volume.mountURL.lastPathComponent
                                             : volume.volumeName)
                                        Text(volume.mountURL.path)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !volume.volumeUUID.isEmpty {
                                        Text(volume.volumeUUID)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(28)
        }
        .navigationTitle("状态")
    }

    private func progressLabel(_ progress: TransferProgress) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return "\(formatter.string(fromByteCount: progress.completedBytes)) / \(formatter.string(fromByteCount: progress.totalBytes))"
    }
}

private struct ProfilesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedProfileID: UUID?

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(selection: $selectedProfileID) {
                    ForEach(model.configuration.profiles) { profile in
                        HStack {
                            Image(systemName: profile.enabled
                                  ? "checkmark.circle.fill"
                                  : "circle")
                                .foregroundStyle(profile.enabled ? .green : .secondary)
                            VStack(alignment: .leading) {
                                Text(profile.name)
                                Text(profile.destination.displayPath.isEmpty
                                     ? "尚未选择目标"
                                     : profile.destination.displayPath)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .tag(profile.id)
                    }
                }
                Divider()
                HStack {
                    Button {
                        model.addProfile()
                        selectedProfileID = model.configuration.profiles.last?.id
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("添加导入规则")
                    Button {
                        if let selectedProfileID {
                            model.removeProfile(selectedProfileID)
                            self.selectedProfileID = model.configuration.profiles.first?.id
                        }
                    } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(selectedProfileID == nil)
                    .help("删除导入规则")
                    Spacer()
                    Button {
                        if let selectedProfileID {
                            model.duplicateProfile(selectedProfileID)
                        }
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(selectedProfileID == nil)
                    .help("复制导入规则")
                }
                .buttonStyle(.borderless)
                .padding(10)
            }
            .frame(minWidth: 220, idealWidth: 250, maxWidth: 320)

            if let selectedProfileID,
               model.configuration.profiles.contains(where: {
                   $0.id == selectedProfileID
               }) {
                ProfileEditor(profileID: selectedProfileID)
            } else {
                ContentUnavailableView(
                    "选择一个导入规则",
                    systemImage: "slider.horizontal.3",
                    description: Text("每个设备和目标可以使用独立规则。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if selectedProfileID == nil {
                selectedProfileID = model.configuration.profiles.first?.id
            }
        }
        .navigationTitle("导入规则")
    }
}

private struct ProfileEditor: View {
    @EnvironmentObject private var model: AppModel
    let profileID: UUID

    private var profile: IngestProfile {
        model.configuration.profiles.first { $0.id == profileID }
            ?? IngestProfile(id: profileID)
    }

    var body: some View {
        Form {
            Section("规则") {
                Toggle("启用此规则", isOn: binding(\.enabled))
                TextField("名称", text: binding(\.name))
            }

            Section("来源设备") {
                LabeledContent("已授权位置") {
                    PathDisplay(path: profile.source.authorizationFolder.displayPath)
                }
                HStack {
                    Button("从已挂载设备配对…") {
                        model.pairSource(for: profileID)
                    }
                    Text("请选择设备卷的根目录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField("卷名", text: sourceBinding(\.volumeName))
                TextField("卷 UUID（留空则不匹配）", text: sourceBinding(\.volumeUUID))
                TextField("设备厂商包含", text: sourceBinding(\.deviceVendor))
                TextField("设备型号包含", text: sourceBinding(\.deviceModel))
                Toggle("要求可移除设备", isOn: sourceBinding(\.requireRemovable))
                Toggle("要求 USB 连接", isOn: sourceBinding(\.requireUSB))
            }

            Section("素材发现") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("来源相对目录（每行一个）")
                    TextEditor(text: relativeFoldersBinding)
                        .font(.body.monospaced())
                        .frame(height: 64)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(.separator)
                        }
                    Text("例如：DCIM/DJI 001")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField("文件扩展名，用逗号分隔", text: extensionsBinding)
            }

            Section("目标位置") {
                LabeledContent("文件夹") {
                    PathDisplay(path: profile.destination.displayPath)
                }
                HStack {
                    Button("选择目标…") {
                        model.chooseDestination(for: profileID)
                    }
                    Button("测试写入") {
                        model.testDestination(for: profileID)
                    }
                    .disabled(!profile.destination.isConfigured)
                }
            }

            Section("日期与命名") {
                TextField("目录模板", text: binding(\.folderTemplate))
                TextField("文件名模板", text: binding(\.filenameTemplate))
                TextField("时区", text: binding(\.timeZoneIdentifier))
                Picker("日期依据", selection: binding(\.dateStrategy)) {
                    ForEach(FileDateStrategy.allCases) { strategy in
                        Text(strategy.displayName).tag(strategy)
                    }
                }
                LabeledContent("预览") {
                    Text(TemplateRenderer.previewPath(
                        folderTemplate: profile.folderTemplate,
                        filenameTemplate: profile.filenameTemplate,
                        date: Date(),
                        sourceFilename: "DJI_0001.MP4",
                        timeZoneIdentifier: profile.timeZoneIdentifier
                    ))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                }
                Text("可用变量：{yyyy} {MM} {dd} {yyyy-MM-dd} {yyyyMMdd} {HHmmss} {originalName} {stem} {extension}")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("传输策略") {
                Picker("工作方式", selection: binding(\.transferMode)) {
                    ForEach(TransferMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker("完整性校验", selection: binding(\.verification)) {
                    ForEach(VerificationMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker("同名文件", selection: binding(\.conflictPolicy)) {
                    ForEach(ConflictPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                Toggle("完成后安全弹出设备", isOn: binding(\.autoEject))
                Toggle(
                    "确认写入 NAS 后删除设备源文件",
                    isOn: binding(\.deleteSourceAfterVerifiedImport)
                )
                if profile.deleteSourceAfterVerifiedImport {
                    Label(
                        "这是不可恢复操作；本地暂存完成并不视为写入 NAS。",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(profile.name)
    }

    private func binding<Value>(
        _ keyPath: WritableKeyPath<IngestProfile, Value>
    ) -> Binding<Value> {
        let fallback = profile[keyPath: keyPath]
        return Binding(
            get: {
                model.configuration.profiles.first {
                    $0.id == profileID
                }?[keyPath: keyPath] ?? fallback
            },
            set: { newValue in
                guard let index = model.configuration.profiles.firstIndex(where: {
                    $0.id == profileID
                }) else { return }
                model.configuration.profiles[index][keyPath: keyPath] = newValue
            }
        )
    }

    private func sourceBinding<Value>(
        _ keyPath: WritableKeyPath<SourceMatcher, Value>
    ) -> Binding<Value> {
        let fallback = profile.source[keyPath: keyPath]
        return Binding(
            get: {
                model.configuration.profiles.first {
                    $0.id == profileID
                }?.source[keyPath: keyPath] ?? fallback
            },
            set: { newValue in
                guard let index = model.configuration.profiles.firstIndex(where: {
                    $0.id == profileID
                }) else { return }
                model.configuration.profiles[index].source[keyPath: keyPath] = newValue
            }
        )
    }

    private var relativeFoldersBinding: Binding<String> {
        Binding(
            get: { profile.source.relativeFolders.joined(separator: "\n") },
            set: { value in
                guard let index = model.configuration.profiles.firstIndex(where: {
                    $0.id == profileID
                }) else { return }
                model.configuration.profiles[index].source.relativeFolders = value
                    .split(whereSeparator: \.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        )
    }

    private var extensionsBinding: Binding<String> {
        Binding(
            get: { profile.source.fileExtensions.joined(separator: ", ") },
            set: { value in
                guard let index = model.configuration.profiles.firstIndex(where: {
                    $0.id == profileID
                }) else { return }
                model.configuration.profiles[index].source.fileExtensions = value
                    .split(separator: ",")
                    .map {
                        $0.trimmingCharacters(
                            in: CharacterSet(charactersIn: ". ")
                        ).lowercased()
                    }
                    .filter { !$0.isEmpty }
            }
        )
    }
}

private struct StorageView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                PageHeader(
                    title: "存储与 NAS",
                    subtitle: "目标由每条导入规则单独设置；这里管理共用待传区和 NAS 连接。"
                )
            }

            Section("本地待传区") {
                LabeledContent("文件夹") {
                    PathDisplay(path: model.configuration.stagingFolder.displayPath)
                }
                Button("选择待传文件夹…") {
                    model.chooseStagingFolder()
                }
                TextField(
                    "容量上限（GB，0 表示不限）",
                    value: $model.configuration.stagingLimitGB,
                    format: .number
                )
                Text("只有在目标不可用或规则要求先暂存时才使用。文件写入 NAS 并校验成功后会自动清理。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("SMB 自动连接") {
                Toggle(
                    "需要时请求 macOS 连接 SMB",
                    isOn: $model.configuration.autoConnectSMB
                )
                TextField(
                    "SMB 地址，例如 smb://nas.example/Media",
                    text: $model.configuration.smbURL
                )
                TextField(
                    "Bonjour 服务名称",
                    text: $model.configuration.bonjourServiceName
                )
                HStack {
                    Button("现在连接") {
                        model.connectSMB()
                    }
                    .disabled(model.configuration.smbURL.isEmpty)
                    Text("认证由 macOS 处理；密码不会写入 NanoIngest 配置。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("事件模型") {
                Label(
                    "设备挂载：Disk Arbitration 通知",
                    systemImage: "bolt.fill"
                )
                Label(
                    "网络卷挂载：NSWorkspace 通知",
                    systemImage: "bolt.fill"
                )
                Label(
                    "NAS 出现：Bonjour _smb._tcp 变化",
                    systemImage: "bolt.fill"
                )
                Text("应用没有定时器扫描、cron 任务或循环轮询。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("存储与 NAS")
    }
}

private struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter: TransferStatus?
    @State private var confirmClear = false

    private var visibleEvents: [TransferEvent] {
        guard let filter else { return model.history }
        return model.history.filter { $0.status == filter }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("筛选", selection: $filter) {
                    Text("全部").tag(TransferStatus?.none)
                    Text("已导入").tag(TransferStatus?.some(.imported))
                    Text("待传").tag(TransferStatus?.some(.staged))
                    Text("已跳过").tag(TransferStatus?.some(.skipped))
                    Text("失败").tag(TransferStatus?.some(.failed))
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 460)
                Spacer()
                Button("清空历史") {
                    confirmClear = true
                }
                .disabled(model.history.isEmpty)
            }
            .padding()
            Divider()

            if visibleEvents.isEmpty {
                ContentUnavailableView(
                    "没有记录",
                    systemImage: "clock.arrow.circlepath"
                )
            } else {
                List(visibleEvents) { event in
                    HistoryRow(event: event)
                        .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
        .confirmationDialog(
            "清空显示历史？导入去重账本会保留。",
            isPresented: $confirmClear
        ) {
            Button("清空历史", role: .destructive) {
                model.clearHistory()
            }
        }
        .navigationTitle("历史记录")
    }
}

private struct GeneralSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                PageHeader(
                    title: "应用设置",
                    subtitle: "控制后台启动、通知和诊断数据。"
                )
            }

            Section("后台运行") {
                Toggle(
                    "登录时启动 NanoIngest",
                    isOn: Binding(
                        get: { model.configuration.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )
                Toggle(
                    "处理完成时发送通知",
                    isOn: Binding(
                        get: { model.configuration.notificationsEnabled },
                        set: { model.setNotificationsEnabled($0) }
                    )
                )
                Text("关闭主窗口不会退出应用；菜单栏图标会继续等待挂载事件。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("配置与诊断") {
                HStack {
                    Button("导出设置…") {
                        model.exportConfiguration()
                    }
                    Button("导入设置…") {
                        model.importConfiguration()
                    }
                    Button("打开应用数据文件夹") {
                        model.revealSupportFolder()
                    }
                }
                LabeledContent("配置") {
                    Text("~/Library/Application Support/NanoIngest/configuration.json")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                Text("这里保存设置、导入账本和历史。SMB 密码不存放在此处。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("安全默认值") {
                Label("默认不删除设备中的任何素材", systemImage: "lock.shield")
                Label("临时文件校验成功后才会成为正式文件", systemImage: "checkmark.shield")
                Label("目标路径不存在时不会在 /Volumes 下创建同名本地目录", systemImage: "externaldrive.badge.exclamationmark")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("应用设置")
    }
}

private struct SetupGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(
                    title: "连接 Osmo Nano",
                    subtitle: "首次配置和日常导入只需要下面几个步骤。"
                )

                GuideStep(
                    number: 1,
                    title: "配置导入规则",
                    detail: "在“导入规则”中连接 Nano，并选择设备卷的根目录完成配对；再选择 NAS 上的目标文件夹。"
                )
                GuideStep(
                    number: 2,
                    title: "允许必要访问",
                    detail: "macOS 首次询问是否允许配件、可移除卷或网络卷访问时选择允许。"
                )
                GuideStep(
                    number: 3,
                    title: "在 Nano 上选择文件传输",
                    detail: "把 Nano 安装到 Vision Dock 并连接 Mac，然后在屏幕上选择“文件传输：内置存储”。"
                )
                GuideStep(
                    number: 4,
                    title: "等待完成通知",
                    detail: "设备卷一挂载，NanoIngest 就会自动处理；无需打开窗口或手动刷新。"
                )

                GroupBox("为什么仍需在 Nano 上操作一次？") {
                    Text("在用户选择文件传输前，Nano 不会把内置存储作为磁盘提供给 macOS。应用只能在卷出现后接管后续流程，不能绕过相机固件的连接确认。")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(30)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .navigationTitle("连接说明")
    }
}

private struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.largeTitle.bold())
            Text(subtitle)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        GroupBox {
            HStack {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.blue)
                Spacer()
                Text(value)
                    .font(.title.bold())
            }
            Text(title)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct HistoryRow: View {
    let event: TransferEvent

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: statusIcon)
                .foregroundStyle(statusColor)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(URL(fileURLWithPath: event.sourcePath).lastPathComponent)
                        .fontWeight(.medium)
                    Text("· \(event.profileName)")
                        .foregroundStyle(.secondary)
                }
                Text(event.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !event.destinationPath.isEmpty {
                    Text(event.destinationPath)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(event.timestamp, style: .relative)
                    .font(.caption)
                Text(ByteCountFormatter.string(
                    fromByteCount: event.byteCount,
                    countStyle: .file
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var statusIcon: String {
        switch event.status {
        case .imported: return "checkmark.circle.fill"
        case .staged: return "tray.and.arrow.up.fill"
        case .skipped: return "forward.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var statusColor: Color {
        switch event.status {
        case .imported: return .green
        case .staged: return .blue
        case .skipped: return .secondary
        case .failed: return .red
        }
    }
}

private struct PathDisplay: View {
    let path: String

    var body: some View {
        Text(path.isEmpty ? "尚未选择" : path)
            .font(.caption.monospaced())
            .foregroundStyle(path.isEmpty ? .secondary : .primary)
            .lineLimit(2)
            .textSelection(.enabled)
    }
}

private struct GuideStep: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(number)")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.blue, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
