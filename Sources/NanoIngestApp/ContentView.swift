import NanoIngestCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: SidebarSection? = .overview

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                Picker(
                    String(localized: "界面模式"),
                    selection: $model.configuration.interfaceMode
                ) {
                    ForEach(InterfaceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(12)

                Divider()

                List(visibleSections, selection: $selection) { section in
                    Label(section.title, systemImage: section.icon)
                        .tag(section)
                }
                .navigationTitle("NanoIngest")
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            switch selection ?? .overview {
            case .overview:
                OverviewView()
            case .permissions:
                PermissionCenterView()
            case .quickSetup:
                SimpleSetupView()
            case .profiles:
                ProfilesView()
            case .storage:
                StorageView()
            case .ledger:
                LedgerView()
            case .general:
                GeneralSettingsView()
            case .help:
                SetupGuideView()
            }
        }
        .onChange(of: model.configuration.interfaceMode) { _, mode in
            if !sections(for: mode).contains(selection ?? .overview) {
                selection = mode == .simple ? .quickSetup : .overview
            }
        }
        .alert(
            "NanoIngest",
            isPresented: Binding(
                get: { model.presentedError != nil },
                set: { if !$0 { model.presentedError = nil } }
            )
        ) {
            Button(String(localized: "好")) {
                model.presentedError = nil
            }
        } message: {
            Text(model.presentedError ?? "")
        }
        .sheet(isPresented: $model.showingPermissionSetup) {
            FullDiskAccessSetupView()
                .environmentObject(model)
                .frame(minWidth: 640, minHeight: 520)
        }
    }

    private var visibleSections: [SidebarSection] {
        sections(for: model.configuration.interfaceMode)
    }

    private func sections(for mode: InterfaceMode) -> [SidebarSection] {
        switch mode {
        case .simple:
            return [.overview, .permissions, .quickSetup, .ledger]
        case .advanced:
            return [
                .overview,
                .permissions,
                .profiles,
                .storage,
                .ledger,
                .general,
                .help
            ]
        }
    }
}

private enum SidebarSection: String, CaseIterable, Identifiable {
    case overview
    case permissions
    case quickSetup
    case profiles
    case storage
    case ledger
    case general
    case help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return String(localized: "状态")
        case .permissions: return String(localized: "权限检查")
        case .quickSetup: return String(localized: "快速设置")
        case .profiles: return String(localized: "导入规则")
        case .storage: return String(localized: "存储与 NAS")
        case .ledger: return String(localized: "导入账本")
        case .general: return String(localized: "应用设置")
        case .help: return String(localized: "连接说明")
        }
    }

    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.50percent"
        case .permissions: return "lock.shield"
        case .quickSetup: return "wand.and.stars"
        case .profiles: return "slider.horizontal.3"
        case .storage: return "externaldrive.connected.to.line.below"
        case .ledger: return "books.vertical"
        case .general: return "gearshape"
        case .help: return "questionmark.circle"
        }
    }
}

private struct PermissionCenterView: View {
    @EnvironmentObject private var model: AppModel

    private var firstProfileID: UUID? {
        model.configuration.profiles.first?.id
    }

    var body: some View {
        Form {
            Section {
                PageHeader(
                    title: String(localized: "权限检查"),
                    subtitle: String(localized: "NanoIngest 只在系统事件发生时检查；这里不会启动定时轮询。")
                )
            }

            Section(String(localized: "必需权限")) {
                PermissionStatusRow(
                    title: String(localized: "完全磁盘访问"),
                    systemImage: "externaldrive.badge.checkmark",
                    check: model.fullDiskAccess
                )
                Text(String(localized: "这是应用的强制运行条件。未通过时，设备监听、自动导入和 NAS 补传全部暂停。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(String(localized: "打开完全磁盘访问设置")) {
                        model.openFullDiskAccessSettings()
                    }
                    Button(String(localized: "在访达中显示应用")) {
                        model.revealApplication()
                    }
                    Button(String(localized: "重新检查")) {
                        model.refreshPermissionStatus()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Section(String(localized: "文件与文件夹")) {
                PermissionStatusRow(
                    title: String(localized: "Nano 来源"),
                    systemImage: "externaldrive",
                    check: model.sourceAccess
                )
                PermissionStatusRow(
                    title: String(localized: "NAS 目标"),
                    systemImage: "network",
                    check: model.destinationAccess
                )
                PermissionStatusRow(
                    title: String(localized: "本地待传区"),
                    systemImage: "tray.full",
                    check: model.stagingAccess
                )
                HStack {
                    if let firstProfileID {
                        Button(String(localized: "测试 Nano 读取")) {
                            model.testSourceAccess(for: firstProfileID)
                        }
                        Button(String(localized: "测试 NAS 写入")) {
                            model.testDestination(for: firstProfileID)
                        }
                    }
                    Button(String(localized: "测试待传区写入")) {
                        model.testStagingFolder()
                    }
                    Button(String(localized: "打开文件与文件夹设置")) {
                        model.openFilesAndFoldersSettings()
                    }
                }
                .disabled(!model.hasRequiredFullDiskAccess)
            }

            Section(String(localized: "系统服务")) {
                PermissionStatusRow(
                    title: String(localized: "本地网络与 Bonjour"),
                    systemImage: "network.badge.shield.half.filled",
                    check: model.localNetworkAccess
                )
                PermissionStatusRow(
                    title: String(localized: "macOS 通知"),
                    systemImage: "bell.badge",
                    check: model.notificationAccess
                )
                HStack {
                    Button(String(localized: "打开本地网络设置")) {
                        model.openLocalNetworkSettings()
                    }
                    Button(String(localized: "请求通知权限")) {
                        model.requestNotificationAccess()
                    }
                    Button(String(localized: "打开通知设置")) {
                        model.openNotificationSettings()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(String(localized: "权限检查"))
    }
}

private struct FullDiskAccessSetupView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(
                        model.hasRequiredFullDiskAccess ? .green : .orange
                    )
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "需要完全磁盘访问"))
                        .font(.largeTitle.bold())
                    Text(String(localized: "这是 NanoIngest 自动读取 Nano、写入 NAS 和在后台补传的必需权限。应用无法替你点击系统授权开关。"))
                        .foregroundStyle(.secondary)
                }
            }

            PermissionStatusRow(
                title: String(localized: "当前检查结果"),
                systemImage: "checkmark.shield",
                check: model.fullDiskAccess
            )

            VStack(alignment: .leading, spacing: 12) {
                SetupStep(number: 1, text: String(localized: "点击“打开系统设置”。"))
                SetupStep(number: 2, text: String(localized: "在“隐私与安全性 → 完全磁盘访问权限”中添加 NanoIngest。"))
                SetupStep(number: 3, text: String(localized: "打开 NanoIngest 旁边的开关；如系统要求，请验证管理员身份。"))
                SetupStep(number: 4, text: String(localized: "返回本应用，权限会自动复查；也可以点击“重新检查”。"))
            }

            Text(String(localized: "如果列表中找不到应用，请先点击“在访达中显示应用”，然后使用系统设置中的“+”选择当前 NanoIngest.app。"))
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            HStack {
                Button(String(localized: "在访达中显示应用")) {
                    model.revealApplication()
                }
                Button(String(localized: "打开系统设置")) {
                    model.openFullDiskAccessSettings()
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Button(String(localized: "重新检查")) {
                    model.refreshPermissionStatus()
                }
                if model.hasRequiredFullDiskAccess {
                    Button(String(localized: "完成")) {
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(String(localized: "稍后设置")) {
                        dismiss()
                    }
                }
            }
        }
        .padding(30)
    }
}

private struct PermissionStatusRow: View {
    let title: String
    let systemImage: String
    let check: PermissionCheck

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .frame(width: 24)
                .foregroundStyle(stateColor)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title)
                        .fontWeight(.medium)
                    Text(stateTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(stateColor)
                }
                Text(check.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
    }

    private var stateTitle: String {
        switch check.state {
        case .checking: return String(localized: "检查中")
        case .granted: return String(localized: "已通过")
        case .actionRequired: return String(localized: "需要处理")
        case .notConfigured: return String(localized: "未配置")
        case .unavailable: return String(localized: "当前不可用")
        }
    }

    private var stateColor: Color {
        switch check.state {
        case .checking: return .blue
        case .granted: return .green
        case .actionRequired: return .red
        case .notConfigured: return .secondary
        case .unavailable: return .orange
        }
    }
}

private struct SetupStep: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(.blue, in: Circle())
            Text(text)
        }
    }
}

private struct SimpleSetupView: View {
    @EnvironmentObject private var model: AppModel

    private var profile: IngestProfile {
        model.configuration.profiles.first ?? IngestProfile()
    }

    private var profileID: UUID {
        profile.id
    }

    var body: some View {
        Form {
            Section {
                PageHeader(
                    title: String(localized: "快速设置"),
                    subtitle: String(localized: "只保留完成自动导入所需的核心选项；更多控制可切换到高级模式。")
                )
            }

            if model.configuration.profiles.count > 1 {
                Section {
                    Label(
                        String(localized: "简单模式只编辑第一条规则；其他 \(model.configuration.profiles.count - 1) 条规则仍会照常运行。"),
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                }
            }

            Section("1. Osmo Nano") {
                PermissionStatusRow(
                    title: String(localized: "读取权限"),
                    systemImage: "externaldrive",
                    check: model.sourceAccess
                )
                LabeledContent(String(localized: "设备位置")) {
                    PathDisplay(path: profile.source.authorizationFolder.displayPath)
                }
                HStack {
                    Button(String(localized: "连接并选择 Nano 的 DCIM…")) {
                        model.pairSource(for: profileID)
                    }
                    Button(String(localized: "测试读取")) {
                        model.testSourceAccess(for: profileID)
                    }
                    .disabled(!profile.source.authorizationFolder.isConfigured)
                }
                TextField(String(localized: "素材目录"), text: sourceFolderBinding)
                TextField(String(localized: "视频类型"), text: extensionsBinding)
                Text(String(localized: "授权 DCIM 后，素材目录通常保持为 DJI_001；视频类型保持 mp4, mov 即可。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(String(localized: "2. NAS 目标")) {
                PermissionStatusRow(
                    title: String(localized: "写入权限"),
                    systemImage: "network",
                    check: model.destinationAccess
                )
                LabeledContent(String(localized: "目标文件夹")) {
                    PathDisplay(path: profile.destination.displayPath)
                }
                HStack {
                    Button(String(localized: "选择目标文件夹…")) {
                        model.chooseDestination(for: profileID)
                    }
                    Button(String(localized: "测试写入")) {
                        model.testDestination(for: profileID)
                    }
                    .disabled(!profile.destination.isConfigured)
                }
                Picker(String(localized: "日期文件夹"), selection: folderLayoutBinding) {
                    ForEach(SimpleFolderLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout)
                    }
                }
                LabeledContent(String(localized: "路径预览")) {
                    Text(TemplateRenderer.previewPath(
                        folderTemplate: profile.folderTemplate,
                        filenameTemplate: profile.filenameTemplate,
                        date: Date(),
                        sourceFilename: "DJI_0001.MP4",
                        timeZoneIdentifier: profile.timeZoneIdentifier
                    ))
                    .font(.caption.monospaced())
                }
                Toggle(
                    String(localized: "完成后安全弹出 Nano"),
                    isOn: profileBinding(\.autoEject)
                )
                Toggle(
                    String(localized: "没有需要传输的媒体时，10 秒后安全弹出 Nano"),
                    isOn: profileBinding(\.autoEjectWhenNoMedia)
                )
            }

            Section(String(localized: "3. NAS 离线时")) {
                PermissionStatusRow(
                    title: String(localized: "待传区写入权限"),
                    systemImage: "tray.full",
                    check: model.stagingAccess
                )
                LabeledContent(String(localized: "本地待传文件夹")) {
                    PathDisplay(path: model.configuration.stagingFolder.displayPath)
                }
                HStack {
                    Button(String(localized: "选择待传文件夹…")) {
                        model.chooseStagingFolder()
                    }
                    Button(String(localized: "测试写入")) {
                        model.testStagingFolder()
                    }
                }
                Text(String(localized: "NAS 不在线时先安全保存到这里；NAS 恢复后自动补传。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                DisclosureGroup(String(localized: "NAS 自动连接（可选）")) {
                    Toggle(
                        String(localized: "需要时请求连接 SMB"),
                        isOn: Binding(
                            get: { model.configuration.autoConnectSMB },
                            set: { model.setAutoConnectSMB($0) }
                        )
                    )
                    PermissionStatusRow(
                        title: String(localized: "本地网络"),
                        systemImage: "network.badge.shield.half.filled",
                        check: model.localNetworkAccess
                    )
                    Text(String(localized: "开启此项后才会启动 Bonjour，并在需要时由 macOS 请求本地网络权限。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(
                        String(localized: "例如 smb://nas.example/Media"),
                        text: $model.configuration.smbURL
                    )
                    Button(String(localized: "现在连接")) {
                        model.connectSMB()
                    }
                    .disabled(model.configuration.smbURL.isEmpty)
                }
            }

            Section(String(localized: "4. 通知")) {
                PermissionStatusRow(
                    title: String(localized: "macOS 通知权限"),
                    systemImage: "bell.badge",
                    check: model.notificationAccess
                )
                Toggle(
                    String(localized: "发送 macOS 通知"),
                    isOn: Binding(
                        get: { model.configuration.notificationsEnabled },
                        set: { model.setNotificationsEnabled($0) }
                    )
                )
                TelegramSettingsSection(showAdvancedOptions: false)
            }

            Section(String(localized: "后台运行")) {
                Toggle(
                    String(localized: "登录时启动 NanoIngest"),
                    isOn: Binding(
                        get: { model.configuration.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )
                Text(String(localized: "关闭窗口后应用仍会留在菜单栏等待设备事件。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(String(localized: "快速设置"))
    }

    private func profileBinding<Value>(
        _ keyPath: WritableKeyPath<IngestProfile, Value>
    ) -> Binding<Value> {
        let fallback = profile[keyPath: keyPath]
        return Binding(
            get: {
                model.configuration.profiles.first?[keyPath: keyPath] ?? fallback
            },
            set: { newValue in
                guard !model.configuration.profiles.isEmpty else { return }
                model.configuration.profiles[0][keyPath: keyPath] = newValue
            }
        )
    }

    private var sourceFolderBinding: Binding<String> {
        Binding(
            get: { profile.source.relativeFolders.first ?? "DJI_001" },
            set: { value in
                guard !model.configuration.profiles.isEmpty else { return }
                let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
                model.configuration.profiles[0].source.relativeFolders = clean.isEmpty
                    ? []
                    : [clean]
            }
        )
    }

    private var extensionsBinding: Binding<String> {
        Binding(
            get: { profile.source.fileExtensions.joined(separator: ", ") },
            set: { value in
                guard !model.configuration.profiles.isEmpty else { return }
                model.configuration.profiles[0].source.fileExtensions = value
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

    private var folderLayoutBinding: Binding<SimpleFolderLayout> {
        Binding(
            get: {
                SimpleFolderLayout(template: profile.folderTemplate)
            },
            set: { layout in
                guard !model.configuration.profiles.isEmpty else { return }
                model.configuration.profiles[0].folderTemplate = layout.template
            }
        )
    }
}

private enum SimpleFolderLayout: String, CaseIterable, Identifiable {
    case yearAndDate
    case date
    case yearMonthDate
    case none

    var id: String { rawValue }

    init(template: String) {
        self = Self.allCases.first { $0.template == template } ?? .yearAndDate
    }

    var displayName: String {
        switch self {
        case .yearAndDate: return String(localized: "年份 / 日期")
        case .date: return String(localized: "仅日期")
        case .yearMonthDate: return String(localized: "年份 / 月份 / 日期")
        case .none: return String(localized: "不创建日期文件夹")
        }
    }

    var template: String {
        switch self {
        case .yearAndDate: return "{yyyy}/{yyyy-MM-dd}"
        case .date: return "{yyyy-MM-dd}"
        case .yearMonthDate: return "{yyyy}/{MM}/{yyyy-MM-dd}"
        case .none: return ""
        }
    }
}

private struct OverviewView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(
                    title: String(localized: "状态"),
                    subtitle: String(localized: "事件驱动运行；空闲时不会扫描磁盘或 NAS。")
                )

                if !model.hasRequiredFullDiskAccess {
                    GroupBox {
                        HStack(spacing: 14) {
                            Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(.red)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(localized: "自动导入已暂停"))
                                    .font(.headline)
                                Text(model.fullDiskAccess.detail)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(String(localized: "设置权限")) {
                                model.showingPermissionSetup = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(4)
                    }
                }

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
                        Button(String(localized: "立即检查")) {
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
                        title: String(localized: "启用的规则"),
                        value: "\(model.configuration.profiles.filter(\.enabled).count)",
                        icon: "slider.horizontal.3"
                    )
                    MetricCard(
                        title: String(localized: "已挂载卷"),
                        value: "\(model.mountedVolumes.count)",
                        icon: "externaldrive"
                    )
                    MetricCard(
                        title: String(localized: "待传记录"),
                        value: "\(model.ledgerRecords.filter { $0.status == .staged }.count)",
                        icon: "tray.and.arrow.up"
                    )
                }

                GroupBox(String(localized: "最近账本更新")) {
                    if model.ledgerRecords.isEmpty {
                        ContentUnavailableView(
                            String(localized: "导入账本为空"),
                            systemImage: "books.vertical",
                            description: Text(String(localized: "处理首个素材后会显示在这里。"))
                        )
                        .frame(maxWidth: .infinity, minHeight: 140)
                    } else {
                        VStack(spacing: 0) {
                            let recent = model.ledgerRecords
                                .sorted { $0.updatedAt > $1.updatedAt }
                                .prefix(6)
                            ForEach(recent) { record in
                                LedgerCompactRow(record: record)
                                if record.id != recent.last?.id {
                                    Divider()
                                }
                            }
                        }
                    }
                }

                GroupBox(String(localized: "当前挂载")) {
                    if model.mountedVolumes.isEmpty {
                        Text(String(localized: "没有检测到可见卷"))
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
        .navigationTitle(String(localized: "状态"))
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
                                     ? String(localized: "尚未选择目标")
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
                    .help(String(localized: "添加导入规则"))
                    Button {
                        if let selectedProfileID {
                            model.removeProfile(selectedProfileID)
                            self.selectedProfileID = model.configuration.profiles.first?.id
                        }
                    } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(selectedProfileID == nil)
                    .help(String(localized: "删除导入规则"))
                    Spacer()
                    Button {
                        if let selectedProfileID {
                            model.duplicateProfile(selectedProfileID)
                        }
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(selectedProfileID == nil)
                    .help(String(localized: "复制导入规则"))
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
                    String(localized: "选择一个导入规则"),
                    systemImage: "slider.horizontal.3",
                    description: Text(String(localized: "每个设备和目标可以使用独立规则。"))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if selectedProfileID == nil {
                selectedProfileID = model.configuration.profiles.first?.id
            }
        }
        .navigationTitle(String(localized: "导入规则"))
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
            Section(String(localized: "规则")) {
                Toggle(String(localized: "启用此规则"), isOn: binding(\.enabled))
                TextField(String(localized: "名称"), text: binding(\.name))
            }

            Section(String(localized: "来源设备")) {
                LabeledContent(String(localized: "已授权位置")) {
                    PathDisplay(path: profile.source.authorizationFolder.displayPath)
                }
                HStack {
                    Button(String(localized: "从已挂载设备配对…")) {
                        model.pairSource(for: profileID)
                    }
                    Button(String(localized: "测试读取")) {
                        model.testSourceAccess(for: profileID)
                    }
                    .disabled(!profile.source.authorizationFolder.isConfigured)
                    Text(String(localized: "请选择 Nano 的 DCIM 文件夹"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField(String(localized: "卷名"), text: sourceBinding(\.volumeName))
                TextField(String(localized: "卷 UUID（留空则不匹配）"), text: sourceBinding(\.volumeUUID))
                TextField(String(localized: "设备厂商包含"), text: sourceBinding(\.deviceVendor))
                TextField(String(localized: "设备型号包含"), text: sourceBinding(\.deviceModel))
                Toggle(String(localized: "要求可移除设备"), isOn: sourceBinding(\.requireRemovable))
                Toggle(String(localized: "要求 USB 连接"), isOn: sourceBinding(\.requireUSB))
            }

            Section(String(localized: "素材发现")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "来源相对目录（每行一个）"))
                    TextEditor(text: relativeFoldersBinding)
                        .font(.body.monospaced())
                        .frame(height: 64)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(.separator)
                        }
                    Text(String(localized: "例如：DJI_001"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField(String(localized: "文件扩展名，用逗号分隔"), text: extensionsBinding)
            }

            Section(String(localized: "目标位置")) {
                LabeledContent(String(localized: "文件夹")) {
                    PathDisplay(path: profile.destination.displayPath)
                }
                HStack {
                    Button(String(localized: "选择目标…")) {
                        model.chooseDestination(for: profileID)
                    }
                    Button(String(localized: "测试写入")) {
                        model.testDestination(for: profileID)
                    }
                    .disabled(!profile.destination.isConfigured)
                }
            }

            Section(String(localized: "日期与命名")) {
                TextField(String(localized: "目录模板"), text: binding(\.folderTemplate))
                TextField(String(localized: "文件名模板"), text: binding(\.filenameTemplate))
                TextField(String(localized: "时区"), text: binding(\.timeZoneIdentifier))
                Picker(String(localized: "日期依据"), selection: binding(\.dateStrategy)) {
                    ForEach(FileDateStrategy.allCases) { strategy in
                        Text(strategy.displayName).tag(strategy)
                    }
                }
                LabeledContent(String(localized: "预览")) {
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
                Text(String(localized: "可用变量：{yyyy} {MM} {dd} {yyyy-MM-dd} {yyyyMMdd} {HHmmss} {originalName} {stem} {extension}"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(String(localized: "传输策略")) {
                Picker(String(localized: "工作方式"), selection: binding(\.transferMode)) {
                    ForEach(TransferMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker(String(localized: "完整性校验"), selection: binding(\.verification)) {
                    ForEach(VerificationMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker(String(localized: "同名文件"), selection: binding(\.conflictPolicy)) {
                    ForEach(ConflictPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                Toggle(String(localized: "完成后安全弹出设备"), isOn: binding(\.autoEject))
                Toggle(
                    String(localized: "没有需要传输的媒体时，10 秒后安全弹出设备"),
                    isOn: binding(\.autoEjectWhenNoMedia)
                )
                Toggle(
                    String(localized: "确认写入 NAS 后删除设备源文件"),
                    isOn: binding(\.deleteSourceAfterVerifiedImport)
                )
                if profile.deleteSourceAfterVerifiedImport {
                    Label(
                        String(localized: "这是不可恢复操作；本地暂存完成并不视为写入 NAS。"),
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
                    title: String(localized: "存储与 NAS"),
                    subtitle: String(localized: "目标由每条导入规则单独设置；这里管理共用待传区和 NAS 连接。")
                )
            }

            Section(String(localized: "本地待传区")) {
                PermissionStatusRow(
                    title: String(localized: "写入权限"),
                    systemImage: "tray.full",
                    check: model.stagingAccess
                )
                LabeledContent(String(localized: "文件夹")) {
                    PathDisplay(path: model.configuration.stagingFolder.displayPath)
                }
                HStack {
                    Button(String(localized: "选择待传文件夹…")) {
                        model.chooseStagingFolder()
                    }
                    Button(String(localized: "测试写入")) {
                        model.testStagingFolder()
                    }
                }
                TextField(
                    String(localized: "容量上限（GB，0 表示不限）"),
                    value: $model.configuration.stagingLimitGB,
                    format: .number
                )
                Text(String(localized: "只有在目标不可用或规则要求先暂存时才使用。文件写入 NAS 并校验成功后会自动清理。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(String(localized: "SMB 自动连接")) {
                Toggle(
                    String(localized: "需要时请求 macOS 连接 SMB"),
                    isOn: Binding(
                        get: { model.configuration.autoConnectSMB },
                        set: { model.setAutoConnectSMB($0) }
                    )
                )
                PermissionStatusRow(
                    title: String(localized: "本地网络与 Bonjour"),
                    systemImage: "network.badge.shield.half.filled",
                    check: model.localNetworkAccess
                )
                TextField(
                    String(localized: "SMB 地址，例如 smb://nas.example/Media"),
                    text: $model.configuration.smbURL
                )
                TextField(
                    String(localized: "Bonjour 服务名称"),
                    text: $model.configuration.bonjourServiceName
                )
                HStack {
                    Button(String(localized: "现在连接")) {
                        model.connectSMB()
                    }
                    .disabled(model.configuration.smbURL.isEmpty)
                    Text(String(localized: "认证由 macOS 处理；密码不会写入 NanoIngest 配置。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(String(localized: "事件模型")) {
                Label(
                    String(localized: "设备挂载：Disk Arbitration 通知"),
                    systemImage: "bolt.fill"
                )
                Label(
                    String(localized: "网络卷挂载：NSWorkspace 通知"),
                    systemImage: "bolt.fill"
                )
                Label(
                    String(localized: "NAS 出现：Bonjour _smb._tcp 变化"),
                    systemImage: "bolt.fill"
                )
                Text(String(localized: "应用没有定时器扫描、cron 任务或循环轮询。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(String(localized: "存储与 NAS"))
    }
}

private struct LedgerView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter = LedgerFilter.all
    @State private var searchText = ""
    @State private var selection = Set<UUID>()
    @State private var confirmRetry = false
    @State private var confirmRemove = false

    private var visibleRecords: [ImportLedgerRecord] {
        model.ledgerRecords.filter { record in
            guard filter.matches(record) else { return false }
            let query = searchText.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            guard !query.isEmpty else { return true }
            return record.sourceRelativePath.localizedCaseInsensitiveContains(query)
                || record.destinationRelativePath
                    .localizedCaseInsensitiveContains(query)
                || record.destinationIdentity
                    .localizedCaseInsensitiveContains(query)
                || profileName(for: record)
                    .localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedRecords: [ImportLedgerRecord] {
        model.ledgerRecords.filter { selection.contains($0.id) }
    }

    private var retryableSelection: Set<UUID> {
        Set(selectedRecords.compactMap { record in
            guard record.retryRequestedAt == nil,
                  record.status == .imported || record.status == .skipped else {
                return nil
            }
            return record.id
        })
    }

    private var cancellableSelection: Set<UUID> {
        Set(selectedRecords.compactMap { record in
            guard record.retryRequestedAt != nil,
                  record.status == .imported || record.status == .skipped else {
                return nil
            }
            return record.id
        })
    }

    private var stagedCount: Int {
        model.ledgerRecords.filter { $0.status == .staged }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker(String(localized: "筛选"), selection: $filter) {
                    ForEach(LedgerFilter.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)
                Spacer()
                Button(String(localized: "请求重传")) {
                    confirmRetry = true
                }
                .disabled(retryableSelection.isEmpty || model.isWorking)
                Button(String(localized: "取消重传")) {
                    model.cancelRetransfer(
                        recordIDs: cancellableSelection
                    )
                }
                .disabled(cancellableSelection.isEmpty || model.isWorking)
                Button(String(localized: "立即补传\(stagedCount > 0 ? String(localized: "（\(stagedCount)）") : "")")) {
                    model.retryStagingNow()
                }
                .disabled(stagedCount == 0 || model.isWorking)
                Button(String(localized: "移除记录"), role: .destructive) {
                    confirmRemove = true
                }
                .disabled(selection.isEmpty || model.isWorking)
            }
            .padding()
            Divider()

            if visibleRecords.isEmpty {
                ContentUnavailableView(
                    model.ledgerRecords.isEmpty ? String(localized: "导入账本为空") : String(localized: "没有匹配的记录"),
                    systemImage: "books.vertical",
                    description: Text(
                        model.ledgerRecords.isEmpty
                            ? String(localized: "处理首个素材后会生成去重记录。")
                            : String(localized: "请调整搜索内容或状态筛选。")
                    )
                )
            } else {
                List(selection: $selection) {
                    ForEach(LedgerTreeBuilder.groups(from: visibleRecords)) { group in
                        Section {
                            OutlineGroup(group.nodes, children: \.children) { node in
                                if let record = node.record {
                                    LedgerRecordRow(
                                        record: record,
                                        profileName: profileName(for: record)
                                    )
                                    .tag(record.id)
                                    .contextMenu {
                                        recordMenu(record)
                                    }
                                } else {
                                    Label(node.title, systemImage: "folder")
                                        .contextMenu {
                                            Button(String(localized: "选择此目录中的全部记录")) {
                                                selection.formUnion(node.recordIDs)
                                            }
                                        }
                                }
                            }
                        } header: {
                            HStack {
                                Image(systemName: "externaldrive.connected.to.line.below")
                                Text(group.title)
                                    .textSelection(.enabled)
                                Spacer()
                                Text(String(localized: "\(group.recordIDs.count) 个文件"))
                                    .foregroundStyle(.secondary)
                            }
                            .contextMenu {
                                Button(String(localized: "选择此目标中的全部记录")) {
                                    selection.formUnion(group.recordIDs)
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .searchable(
            text: $searchText,
            placement: .toolbar,
            prompt: String(localized: "搜索文件名、来源、目标或规则")
        )
        .onChange(of: filter) { _, _ in
            retainVisibleSelection()
        }
        .onChange(of: searchText) { _, _ in
            retainVisibleSelection()
        }
        .confirmationDialog(
            String(localized: "重新传输 \(retryableSelection.count) 个文件？"),
            isPresented: $confirmRetry
        ) {
            Button(String(localized: "校验后原子覆盖原目标"), role: .destructive) {
                model.requestRetransfer(recordIDs: retryableSelection)
            }
            Button(String(localized: "取消"), role: .cancel) {}
        } message: {
            Text(String(localized: "文件会在对应 Nano 下次连接时重新读取；旧目标会保留到新文件写入并校验成功。"))
        }
        .confirmationDialog(
            String(localized: "从账本移除 \(selection.count) 条记录？"),
            isPresented: $confirmRemove
        ) {
            Button(String(localized: "只移除账本记录"), role: .destructive) {
                model.removeLedgerRecords(recordIDs: selection)
                selection.removeAll()
            }
            Button(String(localized: "取消"), role: .cancel) {}
        } message: {
            Text(String(localized: "不会删除 Nano、NAS 或本地待传区中的任何文件。下次连接将按当前冲突策略处理。"))
        }
        .navigationTitle(String(localized: "导入账本"))
    }

    @ViewBuilder
    private func recordMenu(_ record: ImportLedgerRecord) -> some View {
        if record.retryRequestedAt == nil,
           record.status == .imported || record.status == .skipped {
            Button(String(localized: "请求重新传输")) {
                selection = [record.id]
                confirmRetry = true
            }
        }
        if record.retryRequestedAt != nil,
           record.status == .imported || record.status == .skipped {
            Button(String(localized: "取消重新传输")) {
                model.cancelRetransfer(recordIDs: [record.id])
            }
        }
        if record.status == .staged {
            Button(String(localized: "立即尝试补传")) {
                model.retryStagingNow()
            }
        }
        Divider()
        Button(String(localized: "从账本移除…"), role: .destructive) {
            selection = [record.id]
            confirmRemove = true
        }
    }

    private func profileName(for record: ImportLedgerRecord) -> String {
        model.configuration.profiles.first {
            $0.id == record.profileID
        }?.name ?? String(localized: "已删除的规则")
    }

    private func retainVisibleSelection() {
        selection.formIntersection(Set(visibleRecords.map(\.id)))
    }
}

private enum LedgerFilter: String, CaseIterable, Identifiable {
    case all
    case imported
    case staged
    case skipped
    case retryRequested

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return String(localized: "全部")
        case .imported: return String(localized: "已导入")
        case .staged: return String(localized: "待传")
        case .skipped: return String(localized: "已跳过")
        case .retryRequested: return String(localized: "等待重传")
        }
    }

    func matches(_ record: ImportLedgerRecord) -> Bool {
        switch self {
        case .all: return true
        case .imported: return record.status == .imported
        case .staged: return record.status == .staged
        case .skipped: return record.status == .skipped
        case .retryRequested: return record.retryRequestedAt != nil
        }
    }
}

private struct LedgerDestinationGroup: Identifiable {
    let id: String
    let title: String
    let nodes: [LedgerTreeNode]
    let recordIDs: [UUID]
}

private struct LedgerTreeNode: Identifiable {
    let id: String
    let title: String
    let children: [LedgerTreeNode]?
    let record: ImportLedgerRecord?

    var recordIDs: [UUID] {
        if let record {
            return [record.id]
        }
        return children?.flatMap(\.recordIDs) ?? []
    }
}

private enum LedgerTreeBuilder {
    private final class Directory {
        var directories: [String: Directory] = [:]
        var records: [ImportLedgerRecord] = []
    }

    static func groups(
        from records: [ImportLedgerRecord]
    ) -> [LedgerDestinationGroup] {
        let grouped = Dictionary(grouping: records) {
            let identity = $0.destinationIdentity.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            return identity.isEmpty ? String(localized: "未配置目标") : identity
        }

        return grouped.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }.map { destination in
            let root = Directory()
            for record in grouped[destination] ?? [] {
                let components = record.destinationRelativePath
                    .replacingOccurrences(of: "\\", with: "/")
                    .split(separator: "/", omittingEmptySubsequences: true)
                    .map(String.init)
                var directory = root
                for component in components.dropLast() {
                    if directory.directories[component] == nil {
                        directory.directories[component] = Directory()
                    }
                    directory = directory.directories[component]!
                }
                directory.records.append(record)
            }

            let nodes = makeNodes(
                from: root,
                identity: destination,
                relativePath: ""
            )
            return LedgerDestinationGroup(
                id: destination,
                title: destination,
                nodes: nodes,
                recordIDs: nodes.flatMap(\.recordIDs)
            )
        }
    }

    private static func makeNodes(
        from directory: Directory,
        identity: String,
        relativePath: String
    ) -> [LedgerTreeNode] {
        let directoryNodes = directory.directories.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }.map { name -> LedgerTreeNode in
            let path = relativePath.isEmpty ? name : "\(relativePath)/\(name)"
            let child = directory.directories[name]!
            return LedgerTreeNode(
                id: "folder:\(identity):\(path)",
                title: name,
                children: makeNodes(
                    from: child,
                    identity: identity,
                    relativePath: path
                ),
                record: nil
            )
        }

        let recordNodes = directory.records.sorted {
            $0.destinationRelativePath.localizedStandardCompare(
                $1.destinationRelativePath
            ) == .orderedAscending
        }.map { record in
            let filename = URL(
                fileURLWithPath: record.destinationRelativePath
            ).lastPathComponent
            return LedgerTreeNode(
                id: "record:\(record.id.uuidString)",
                title: filename.isEmpty
                    ? URL(fileURLWithPath: record.sourceRelativePath)
                        .lastPathComponent
                    : filename,
                children: nil,
                record: record
            )
        }
        return directoryNodes + recordNodes
    }
}

private struct GeneralSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmReset = false

    private var stagedRecordCount: Int {
        model.ledgerRecords.filter { $0.status == .staged }.count
    }

    var body: some View {
        Form {
            Section {
                PageHeader(
                    title: String(localized: "应用设置"),
                    subtitle: String(localized: "控制后台启动、通知和诊断数据。")
                )
            }

            Section(String(localized: "后台运行")) {
                PermissionStatusRow(
                    title: String(localized: "macOS 通知"),
                    systemImage: "bell.badge",
                    check: model.notificationAccess
                )
                Toggle(
                    String(localized: "登录时启动 NanoIngest"),
                    isOn: Binding(
                        get: { model.configuration.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )
                Toggle(
                    String(localized: "处理完成时发送通知"),
                    isOn: Binding(
                        get: { model.configuration.notificationsEnabled },
                        set: { model.setNotificationsEnabled($0) }
                    )
                )
                Text(String(localized: "关闭主窗口不会退出应用；菜单栏图标会继续等待挂载事件。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Telegram Bot") {
                TelegramSettingsSection(showAdvancedOptions: true)
            }

            Section(String(localized: "配置与诊断")) {
                HStack {
                    Button(String(localized: "导出设置…")) {
                        model.exportConfiguration()
                    }
                    Button(String(localized: "导入设置…")) {
                        model.importConfiguration()
                    }
                    Button(String(localized: "打开应用数据文件夹")) {
                        model.revealSupportFolder()
                    }
                }
                LabeledContent(String(localized: "配置")) {
                    Text("~/Library/Application Support/NanoIngest/configuration.json")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                Text(String(localized: "这里保存设置和导入账本。SMB 密码不存放在此处。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(String(localized: "重置")) {
                Button(String(localized: "重置 NanoIngest…"), role: .destructive) {
                    confirmReset = true
                }
                .disabled(model.isWorking)
                Text(String(localized: "恢复首次使用状态并清空设置和导入账本。不会备份，也不会删除 Nano、NAS 或本地待传区中的素材。macOS 系统权限不会被撤销。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(String(localized: "安全默认值")) {
                Label(String(localized: "默认不删除设备中的任何素材"), systemImage: "lock.shield")
                Label(String(localized: "临时文件校验成功后才会成为正式文件"), systemImage: "checkmark.shield")
                Label(String(localized: "目标路径不存在时不会在 /Volumes 下创建同名本地目录"), systemImage: "externaldrive.badge.exclamationmark")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(String(localized: "应用设置"))
        .confirmationDialog(
            String(localized: "将 NanoIngest 重置为初始状态？"),
            isPresented: $confirmReset
        ) {
            Button(String(localized: "清空设置和导入账本"), role: .destructive) {
                model.resetToInitialState()
            }
            Button(String(localized: "取消"), role: .cancel) {}
        } message: {
            if stagedRecordCount > 0 {
                Text(String(localized: "当前有 \(stagedRecordCount) 条待传记录。暂存文件会保留，但重置后不会再自动补传。此操作不会创建备份。"))
            } else {
                Text(String(localized: "此操作不会创建备份，也不会删除任何素材文件。"))
            }
        }
    }
}

private struct TelegramSettingsSection: View {
    @EnvironmentObject private var model: AppModel
    let showAdvancedOptions: Bool

    var body: some View {
        Toggle(
            String(localized: "启用 Telegram Bot 通知"),
            isOn: $model.configuration.telegram.enabled
        )

        if model.configuration.telegram.enabled {
            SecureField(
                "Bot Token",
                text: $model.configuration.telegram.botToken
            )
            TextField(
                String(localized: "Chat ID 或 @频道用户名"),
                text: $model.configuration.telegram.chatID
            )

            HStack {
                Button(String(localized: "发送测试消息")) {
                    model.testTelegram()
                }
                .disabled(
                    model.configuration.telegram.botToken
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty
                    || model.configuration.telegram.chatID
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty
                )
                Button(String(localized: "移除 Token"), role: .destructive) {
                    model.clearTelegramToken()
                }
                .disabled(model.configuration.telegram.botToken.isEmpty)
            }

            Text(model.telegramStatusText)
                .font(.caption)
                .foregroundStyle(.secondary)

            if showAdvancedOptions {
                Toggle(
                    String(localized: "匹配的设备连接时通知"),
                    isOn: $model.configuration.telegram.notifyOnDeviceConnected
                )
                Toggle(
                    String(localized: "确认有新素材并开始传输时通知"),
                    isOn: $model.configuration.telegram.notifyOnStart
                )
                Toggle(
                    String(localized: "传输完成时通知"),
                    isOn: $model.configuration.telegram.notifyOnSuccess
                )
                Toggle(
                    String(localized: "进入本地待传区时通知"),
                    isOn: $model.configuration.telegram.notifyOnStaged
                )
                Toggle(
                    String(localized: "传输失败时通知"),
                    isOn: $model.configuration.telegram.notifyOnFailure
                )
                Toggle(
                    String(localized: "待传区开始或完成补传时通知"),
                    isOn: $model.configuration.telegram.notifyOnStagingFlush
                )
                Toggle(
                    String(localized: "设备安全弹出时通知"),
                    isOn: $model.configuration.telegram.notifyOnSafeEject
                )
            }

            Text(String(localized: "Token 会随应用配置自动保存，也会包含在设置导出文件中。请妥善保管配置文件。先在 Telegram 中向机器人发送 /start；机器人不能主动联系从未与它互动过的用户。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct SetupGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(
                    title: String(localized: "连接 Osmo Nano"),
                    subtitle: String(localized: "首次配置和日常导入只需要下面几个步骤。")
                )

                GuideStep(
                    number: 1,
                    title: String(localized: "配置导入规则"),
                    detail: String(localized: "在“导入规则”中连接 Nano，并选择设备上的 DCIM 文件夹完成授权与配对；再选择 NAS 上的目标文件夹。")
                )
                GuideStep(
                    number: 2,
                    title: String(localized: "允许必要访问"),
                    detail: String(localized: "macOS 首次询问是否允许配件、可移除卷或网络卷访问时选择允许。")
                )
                GuideStep(
                    number: 3,
                    title: String(localized: "在 Nano 上选择文件传输"),
                    detail: String(localized: "把 Nano 安装到 Vision Dock 并连接 Mac，然后在屏幕上选择“文件传输：内置存储”。")
                )
                GuideStep(
                    number: 4,
                    title: String(localized: "等待完成通知"),
                    detail: String(localized: "设备卷一挂载，NanoIngest 就会自动处理；无需打开窗口或手动刷新。")
                )

                GroupBox(String(localized: "为什么仍需在 Nano 上操作一次？")) {
                    Text(String(localized: "在用户选择文件传输前，Nano 不会把内置存储作为磁盘提供给 macOS。应用只能在卷出现后接管后续流程，不能绕过相机固件的连接确认。"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(30)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .navigationTitle(String(localized: "连接说明"))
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

private struct LedgerCompactRow: View {
    let record: ImportLedgerRecord

    var body: some View {
        HStack(spacing: 12) {
            LedgerStatusIcon(record: record)
            VStack(alignment: .leading, spacing: 3) {
                Text(URL(
                    fileURLWithPath: record.destinationRelativePath
                ).lastPathComponent)
                .fontWeight(.medium)
                Text(record.destinationRelativePath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(record.updatedAt, style: .relative)
                    .font(.caption)
                Text(ByteCountFormatter.string(
                    fromByteCount: record.sourceByteCount,
                    countStyle: .file
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
    }
}

private struct LedgerRecordRow: View {
    let record: ImportLedgerRecord
    let profileName: String

    var body: some View {
        HStack(spacing: 12) {
            LedgerStatusIcon(record: record)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(URL(
                        fileURLWithPath: record.destinationRelativePath
                    ).lastPathComponent)
                    .fontWeight(.medium)
                    Text("· \(profileName)")
                        .foregroundStyle(.secondary)
                    if record.retryRequestedAt != nil {
                        Text(String(localized: "等待重传"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
                Text(String(localized: "来源：\(record.sourceRelativePath)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(String(localized: "目标：\(record.destinationRelativePath)"))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(statusTitle)
                    .font(.caption.weight(.medium))
                Text(ByteCountFormatter.string(
                    fromByteCount: record.sourceByteCount,
                    countStyle: .file
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
                Text(record.updatedAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var statusTitle: String {
        if record.retryRequestedAt != nil {
            return String(localized: "等待重传")
        }
        switch record.status {
        case .imported: return String(localized: "已导入")
        case .staged: return String(localized: "待传")
        case .skipped: return String(localized: "已跳过")
        case .failed: return String(localized: "失败")
        }
    }
}

private struct LedgerStatusIcon: View {
    let record: ImportLedgerRecord

    var body: some View {
        Image(systemName: icon)
            .foregroundStyle(color)
            .frame(width: 22)
    }

    private var icon: String {
        if record.retryRequestedAt != nil {
            return "arrow.clockwise.circle.fill"
        }
        switch record.status {
        case .imported: return "checkmark.circle.fill"
        case .staged: return "tray.and.arrow.up.fill"
        case .skipped: return "forward.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var color: Color {
        if record.retryRequestedAt != nil {
            return .orange
        }
        switch record.status {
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
        Text(path.isEmpty ? String(localized: "尚未选择") : path)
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
