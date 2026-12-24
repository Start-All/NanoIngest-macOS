import SwiftUI
import NanoIngestCore

struct RuleSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @State private var deleting: IngestProfile?

    private var rule: IngestProfile? {
        model.configuration.profiles.first { $0.id == state.profileID } ?? model.primaryProfile
    }

    var body: some View {
        Form {
            Section {
                Picker("导入规则", selection: Binding<UUID?>(
                    get: { rule?.id }, set: { state.profileID = $0 }
                )) {
                    ForEach(model.configuration.profiles) { profile in
                        Text(profile.displayName + (profile.enabled ? "" : String(localized: "（已停用）")))
                            .tag(Optional(profile.id))
                    }
                }
                .help(rule?.displayName ?? "")
                if model.isWorking {
                    Label("传输完成后可以修改规则。", systemImage: "lock")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            if let rule {
                RuleEditor(rule: Binding(get: {
                    model.configuration.profiles.first { $0.id == rule.id } ?? rule
                }, set: { value in
                    if model.canChangeFolders, let i = model.configuration.profiles.firstIndex(where: { $0.id == rule.id }) {
                        model.configuration.profiles[i] = value
                    }
                }))
                .id(rule.id)
                .disabled(!model.canChangeFolders)
            }
        }
        .formStyle(.grouped)
        .onAppear { state.profileID = rule?.id }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("添加导入规则", systemImage: "plus") { state.profileID = model.addProfile() }
                    .help("添加导入规则")
                    .disabled(!model.canChangeFolders)
                Button("复制导入规则", systemImage: "plus.square.on.square") {
                    if let rule { state.profileID = model.duplicateProfile(rule.id) }
                }
                .help("复制导入规则")
                .disabled(!model.canChangeFolders)
                Button("删除导入规则", systemImage: "trash", role: .destructive) {
                    deleting = rule
                }
                .help("删除导入规则")
                .disabled(!model.canChangeFolders)
            }
        }
        .alert(item: $deleting) { profile in
            Alert(title: Text("删除规则“\(profile.displayName)”？"),
                  message: Text("不会删除素材或导入记录。"),
                  primaryButton: .destructive(Text("删除")) {
                      guard !model.isWorking else { return }
                      model.removeProfile(profile.id)
                      if !model.configuration.profiles.contains(where: { $0.id == profile.id }) {
                          state.profileID = model.configuration.profiles.first?.id
                      }
                  }, secondaryButton: .cancel())
        }
    }
}

private struct RuleEditor: View {
    @EnvironmentObject private var model: AppModel
    @Binding var rule: IngestProfile
    @State private var confirmCleanup = false
    @State private var showSourceDetails = false
    @State private var showNaming = false

    var body: some View {
        Section {
            Toggle("启用此规则", isOn: $rule.enabled)
            TextField("规则名称", text: $rule.name)
            FileChoice(title: String(localized: "从相机导入"), icon: "camera",
                       folder: rule.source.authorizationFolder, hint: String(localized: "选择相机上的 DCIM 文件夹")) {
                model.pairSource(for: rule.id)
            }
            FileChoice(title: String(localized: "保存到"), icon: "folder", folder: rule.destination,
                       hint: String(localized: "NAS、外置硬盘或此 Mac")) {
                model.chooseDestination(for: rule.id)
            }
            if rule.source.authorizationFolder.isConfigured {
                Button("查看设备") { state.sheet = .camera(rule.id) }
            }
        }

        Section("整理文件") {
            RuleNaming(rule: $rule, expanded: $showNaming)
        }

        Section("传输与校验") {
            rulePicker(String(localized: "工作方式"), selection: $rule.transferMode) {
                ForEach(TransferMode.allCases) { mode in Text(mode.displayName).tag(mode) }
            }
            rulePicker(String(localized: "完整性校验"), selection: $rule.verification) {
                ForEach(VerificationMode.allCases) { mode in Text(mode.displayName).tag(mode) }
            }
            rulePicker(String(localized: "同名文件"), selection: $rule.conflictPolicy) {
                ForEach(ConflictPolicy.allCases) { mode in Text(mode.displayName).tag(mode) }
            }
            if rule.verification != .sha256 {
                Text("替换已有文件和补传时始终执行 SHA-256 校验。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if rule.conflictPolicy == .replace {
                Label("同名文件内容不同时会替换目标，请保留需要的旧副本。", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            }
        }

        Section("相机与原件") {
            Toggle("完成后安全弹出设备", isOn: $rule.autoEject)
            Toggle("没有新素材时，10 秒后安全弹出", isOn: $rule.autoEjectWhenNoMedia)
            Toggle("直传校验通过后删除相机原件", isOn: Binding(
                get: { rule.deleteSourceAfterVerifiedImport },
                set: { if $0 { confirmCleanup = true } else { rule.deleteSourceAfterVerifiedImport = false } }
            ))
            .alert("允许删除相机原件？", isPresented: $confirmCleanup) {
                Button("取消", role: .cancel) {}
                Button("允许删除", role: .destructive) { rule.deleteSourceAfterVerifiedImport = true }
            } message: {
                Text("所有匹配规则都允许时，成功直传并通过 SHA-256 校验的原件会被永久删除。暂存和跳过不会删除原件。")
            }
            .disabled(rule.transferMode == .alwaysStage && !rule.deleteSourceAfterVerifiedImport)
            if rule.deleteSourceAfterVerifiedImport && rule.transferMode == .alwaysStage {
                Label("暂存会保留原件。切换到直传前，请检查删除设置。", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            } else if rule.canDeleteOriginals {
                Label("已开启永久删除。直传时将强制执行 SHA-256 校验。", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            }
        }
        Section {
            DisclosureGroup("设备匹配与扫描范围", isExpanded: $showSourceDetails) {
                SourceOptions(source: $rule.source)
            }
        }
    }

    private func rulePicker<Value: Hashable, Options: View>(
        _ title: String, selection: Binding<Value>, @ViewBuilder options: () -> Options
    ) -> some View {
        let picker = Picker(title, selection: selection, content: options)
        return ViewThatFits(in: .horizontal) {
            picker
            VStack(alignment: .leading, spacing: 5) {
                Text(title).accessibilityHidden(true)
                picker.labelsHidden()
            }
        }
    }

    @EnvironmentObject private var state: LibraryState
}

private struct RuleNaming: View {
    @Binding var rule: IngestProfile
    @Binding var expanded: Bool
    private let presets = ["{yyyy}/{yyyy-MM-dd}", "{yyyy-MM-dd}", "{yyyy}/{MM}/{yyyy-MM-dd}", ""]
    private var preset: Binding<Int> {
        Binding(get: { presets.firstIndex(of: rule.folderTemplate) ?? presets.count },
                set: { if presets.indices.contains($0) { rule.folderTemplate = presets[$0] } else { expanded = true } })
    }

    var body: some View {
        Picker("文件夹结构", selection: preset) {
            Text("年份 / 日期").tag(0)
            Text("仅日期").tag(1)
            Text("年份 / 月份 / 日期").tag(2)
            Text("不创建日期文件夹").tag(3)
            Text("自定义…").tag(4)
        }
        LabeledContent("预览") {
            let path = TemplateRenderer.previewPath(folderTemplate: rule.folderTemplate,
                filenameTemplate: rule.filenameTemplate, date: Date(), sourceFilename: "DJI_0001.MP4",
                timeZoneIdentifier: rule.timeZoneIdentifier)
            Text(path).font(.callout.monospaced()).lineLimit(2).truncationMode(.middle)
                .textSelection(.enabled).help(path)
        }
        DisclosureGroup("自定义命名与日期", isExpanded: $expanded) {
            TextField("目录模板", text: $rule.folderTemplate)
            TextField("文件名模板", text: $rule.filenameTemplate)
            Text(verbatim: "{yyyy}  {MM}  {dd}  {yyyy-MM-dd}  {yyyyMMdd}  {HH}  {mm}  {ss}  {HHmmss}")
                .font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            Text("仅文件名可用  {originalName}  {stem}  {extension}")
                .font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            Picker("日期依据", selection: $rule.dateStrategy) {
                ForEach(FileDateStrategy.allCases) { date in Text(date.displayName).tag(date) }
            }
            TextField("时区", text: $rule.timeZoneIdentifier)
            if TimeZone(identifier: rule.timeZoneIdentifier) == nil {
                Button("使用系统时区") { rule.timeZoneIdentifier = TimeZone.current.identifier }
            }
        }
    }
}

/// Keep punctuation in the text field while typing. The engine receives a
/// normalized array immediately, without deleting a just-entered separator.
private struct SourceOptions: View {
    @Binding var source: SourceMatcher
    @State private var folders = ""
    @State private var types = ""

    var body: some View {
        TextField("卷名称", text: $source.volumeName)
        TextField("卷 UUID", text: $source.volumeUUID)
        TextField("厂商", text: $source.deviceVendor)
        TextField("型号", text: $source.deviceModel)
        Toggle("要求可移除设备", isOn: $source.requireRemovable)
        Toggle("要求 USB 连接", isOn: $source.requireUSB)
        VStack(alignment: .leading) {
            Text("相对目录，每行一个")
            TextEditor(text: $folders).font(.body.monospaced()).frame(minHeight: 60)
                .onChange(of: source.relativeFolders, initial: true) { _, values in
                    if Self.folderList(folders) != values { folders = values.joined(separator: "\n") }
                }
                .onChange(of: folders) { _, input in
                    let values = Self.folderList(input)
                    if values != source.relativeFolders { source.relativeFolders = values }
                }
        }
        TextField("扩展名，用逗号分隔", text: $types)
            .onChange(of: source.fileExtensions, initial: true) { _, values in
                if Self.extensionList(types) != values { types = values.joined(separator: ", ") }
            }
            .onChange(of: types) { _, input in
                let values = Self.extensionList(input)
                if values != source.fileExtensions { source.fileExtensions = values }
            }
    }

    private static func folderList(_ input: String) -> [String] {
        input.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func extensionList(_ input: String) -> [String] {
        input.split { $0 == "," || $0 == "，" }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased() }
            .filter { !$0.isEmpty }
    }
}
