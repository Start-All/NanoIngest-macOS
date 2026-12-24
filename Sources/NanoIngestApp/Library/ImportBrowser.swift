import SwiftUI
import NanoIngestCore

/// A single, resizable browser with the same file selection for keyboard,
/// context menu and inspector. Folders are native disclosure rows.
struct ImportBrowser: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.interfaceMotion) private var motion
    @StateObject private var results = BrowserResults()
    @State private var columns = TableColumnCustomization<LedgerProjection.Row>()

    private var input: BrowserInput {
        BrowserInput(generation: model.library.generation, query: state.query,
                     names: Dictionary(uniqueKeysWithValues: model.configuration.profiles.map { ($0.id, $0.name) }))
    }
    private var selection: LedgerProjection.Selection { results.snapshot.selection(for: state.selected) }
    private var selectedFile: ImportLedgerRecord? {
        guard state.selected.count == 1, case .file(let id) = state.selected.first else { return nil }
        return results.snapshot.record(id)
    }
    private var editable: Bool { !results.updating && !model.isWorking && model.blockingIssue == nil }

    var body: some View {
        VStack(spacing: 0) {
            if state.screen == .queue { QueueHeading() }
            Group {
                if state.screen == .history {
                    // Use the native table metrics independently of the window's text size.
                    table.environment(\.font, nil)
                } else {
                    table.environment(\.defaultMinListRowHeight, 28)
                }
            }
            .alternatingRowBackgrounds(results.snapshot.rows.isEmpty ? .disabled : .enabled)
            .overlay { placeholder }
            footer
        }
        .inspector(isPresented: $state.inspector) {
            ImportInspector(file: selectedFile, count: selection.all.count)
                .inspectorColumnWidth(min: 244, ideal: 282, max: 440)
        }
        .toolbar { tools }
        .searchable(text: $state.query.text, placement: .toolbar, prompt: Text("搜索"))
        .task(id: input) { await results.update(from: model, state: state, input: input) }
        .onChange(of: results.ordering) { _, _ in results.sort(&state.query) }
        .alert(item: $results.confirmation) { change in
            results.confirm(change, model: model, state: state)
        }
    }

    private var table: some View {
        Table(results.snapshot.rows, children: \.children, selection: $state.selected,
              sortOrder: $results.ordering, columnCustomization: $columns) {
            TableColumn("名称", value: \.name) { row in
                HStack(spacing: 7) {
                    if row.record != nil {
                        Image(systemName: "film").foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "folder.fill").foregroundStyle(.blue)
                    }
                    Text(row.name).lineLimit(1).truncationMode(.middle)
                }
                .help(row.record?.destinationRelativePath ?? row.name)
            }
            .width(min: 182, ideal: 290)
            .customizationID("file")
            TableColumn("状态", value: \.status) { row in
                if let record = row.record {
                    ReceiptStatus(file: record)
                } else if case .folder(let folder) = row.item {
                    Text(FileCount.text(folder.records.count)).foregroundStyle(.secondary)
                }
            }
            .width(min: 105, ideal: 118, max: 145)
            .customizationID("status")
            TableColumn("位置", value: \.location) { row in
                Text(row.location).lineLimit(1).truncationMode(.middle)
            }
            .width(min: 82, ideal: 102, max: 210)
            .customizationID("location")
            TableColumn("大小", value: \.bytes) { row in
                if let record = row.record {
                    Text(FileSize.text(record.sourceByteCount)).monospacedDigit().lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .width(min: 74, ideal: 84, max: 104)
            .customizationID("size")
            TableColumn("更新时间", value: \.updated) { row in
                if let record = row.record {
                    ReceiptDate(date: record.updatedAt)
                }
            }
            .width(min: 105, ideal: 180, max: 215)
            .customizationID("updated")
        }
        .contextMenu(forSelectionType: LedgerProjection.Item.ID.self) { ids in
            if !ids.isEmpty { actions(for: ids) }
        } primaryAction: { ids in
            if ids.count == 1, case .file(let id) = ids.first, let file = results.snapshot.record(id) {
                model.reveal(file)
            }
        }
        .onDeleteCommand {
            if editable, !selection.all.isEmpty {
                results.confirmation = .init(ids: selection.all, remove: true)
            }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if results.snapshot.rows.isEmpty {
            if results.updating {
                ProgressView().controlSize(.small)
            } else if model.ledgerIssue != nil {
                ContentUnavailableView("无法读取导入记录", systemImage: "exclamationmark.triangle")
            } else if state.screen == .queue && model.library.queued.isEmpty {
                ContentUnavailableView {
                    Label("没有等待补传的文件", systemImage: "tray")
                } description: {
                    Text("队列为空。目标离线时，可以先把文件暂存在此 Mac 上。")
                } actions: {
                    Button("存储设置…") { state.preferences(.storage) }
                }
            } else if model.ledgerRecords.isEmpty {
                ContentUnavailableView {
                    Label("等待导入", systemImage: "cable.connector")
                } description: {
                    Text("连接相机并选择文件传输。完成导入后，文件会显示在这里。")
                } actions: {
                    Button("检查访问权限…") { state.sheet = .access }
                }
            } else {
                ContentUnavailableView {
                    Label("没有符合条件的文件", systemImage: "magnifyingglass")
                } actions: {
                    Button("显示所有文件") { state.show(state.screen == .queue ? .staged : .all) }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var tools: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if state.screen == .history {
                Picker("筛选状态", selection: $state.query.filter) {
                    ForEach(HistoryFilter.allCases, id: \.self) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()
                .help("筛选状态")
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button("立即检查", systemImage: "arrow.clockwise", action: model.scanNow)
                .disabled(!model.canScan)
                .help("立即检查已挂载设备")
                .keyboardShortcut("r")
            Toggle("按文件夹分组", systemImage: "folder", isOn: Binding(
                get: { state.query.order == .folders },
                set: { grouped in
                    results.ordering = grouped ? [] : [.init(\.updated, order: .reverse)]
                }
            ))
            .help("按文件夹分组")
            .keyboardShortcut("g", modifiers: [.command, .control])
            Menu("更多操作", systemImage: "ellipsis.circle") {
                if !state.selected.isEmpty {
                    actions(for: state.selected)
                    Divider()
                }
                Button(model.pendingAction, systemImage: "tray.and.arrow.up", action: model.retryStagingNow)
                    .disabled(!model.canResume)
                if let profile = model.primaryProfile, profile.destination.isConfigured {
                    Button("打开目标文件夹", systemImage: "folder") { model.reveal(profile.destination) }
                }
                Divider()
                Button("导入规则…", systemImage: "slider.horizontal.3") { state.navigate(.rules) }
                Button("存储设置…", systemImage: "externaldrive") { state.preferences(.storage) }
                Button("检查访问权限…", systemImage: "checkmark.shield") { state.sheet = .access }
                Button("运行日志", systemImage: "waveform.path.ecg") { state.sheet = .activity }
                PreferencesButton()
            }
            .help("更多操作")
            Toggle("文件信息", systemImage: "sidebar.right", isOn: $state.inspector.animation(motion.selection))
                .help("文件信息")
                .keyboardShortcut("i")
        }
    }

    @ViewBuilder
    private func actions(for ids: Set<LedgerProjection.Item.ID>) -> some View {
        let group = results.snapshot.selection(for: ids)
        if ids.count == 1, case .file(let id) = ids.first, let file = results.snapshot.record(id) {
            Button("在访达中显示", systemImage: "magnifyingglass") { model.reveal(file) }
            Button("文件信息", systemImage: "info.circle") {
                state.selected = ids
                withAnimation(motion.selection) { state.inspector = true }
            }
            Divider()
        }
        if !group.retry.isEmpty {
            Button("请求重传…", systemImage: "arrow.clockwise") {
                results.confirmation = .init(ids: group.retry, remove: false)
            }
            .disabled(!editable)
        }
        if !group.cancel.isEmpty {
            Button("取消重传", systemImage: "xmark.circle") { model.cancelRetransfer(recordIDs: group.cancel) }
                .disabled(!editable)
        }
        Button("移除记录…", systemImage: "minus.circle", role: .destructive) {
            results.confirmation = .init(ids: group.all, remove: true)
        }
        .disabled(!editable || group.all.isEmpty)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if selection.all.isEmpty {
                Text(FileCount.text(results.snapshot.visible.count))
            } else {
                Text("已选择 \(selection.all.count) 个文件")
            }
            if let file = selectedFile {
                Text(file.checkDescription).lineLimit(1)
                Spacer()
                Button("在访达中显示") { model.reveal(file) }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            } else if !selection.all.isEmpty {
                Spacer()
                Menu("所选文件") { actions(for: state.selected) }
                    .fixedSize()
            } else {
                Spacer()
                if !model.isWorking {
                    Text(model.destinationAccess.state == .unavailable && !model.library.queued.isEmpty
                         ? String(localized: "目标离线") : model.statusText).lineLimit(1).truncationMode(.middle)
                        .help(model.detailText)
                }
            }
        }
        .foregroundStyle(.secondary)
        .font(.system(size: 13))
        .controlSize(.small)
        .padding(.horizontal, 16)
        .frame(height: 34)
        .overlay(alignment: .top) { Divider() }
    }
}

private struct ReceiptDate: View {
    let date: Date

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(date, format: .dateTime.year().month(.abbreviated).day().hour().minute())
                .fixedSize()
            Text(date, format: .dateTime.year(.twoDigits).month(.twoDigits).day().hour().minute())
                .fixedSize()
            Text(date, format: .dateTime.year().month(.twoDigits).day())
        }
        .lineLimit(1)
        .help(date.formatted(date: .long, time: .standard))
        .accessibilityLabel(date.formatted(date: .long, time: .standard))
    }
}
