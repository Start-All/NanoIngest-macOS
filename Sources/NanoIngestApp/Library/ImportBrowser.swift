import SwiftUI
import NanoIngestCore

// These are defaults only. Users can still restore a hidden column from
// the table header, and keep their own sorting, selection and column order.
struct BrowserColumns: Hashable {
    let location: Visibility
    let size: Visibility
    let updated: Visibility

    init(width: CGFloat) {
        location = width >= 720 ? .visible : .hidden
        updated = width >= 610 ? .visible : .hidden
        size = width >= 485 ? .visible : .hidden
    }

    func nameLimit(in width: CGFloat) -> CGFloat {
        // Reserve each metadata column's reading width plus table spacing.
        var reserved: CGFloat = 186
        if size == .visible { reserved += 100 }
        if updated == .visible { reserved += 177 }
        if location == .visible { reserved += 120 }
        return max(224, width - reserved)
    }
}

enum BrowserPresentation: Equatable {
    case compact, regular

    init?(width: CGFloat, previous: BrowserPresentation? = nil) {
        // Split views propose small temporary sizes before layout. Wait until
        // there is room for the name and status before presenting anything.
        guard width >= 360 else { return nil }
        // Wait for a little extra room before restoring the inspector. A
        // split-view divider settling near 860 pt should not swap the toolbar
        // and file info sheet back and forth.
        let threshold: CGFloat = previous == .compact ? 884 : 860
        self = width < threshold ? .compact : .regular
    }
}

/// A single, resizable browser with the same file selection for keyboard,
/// context menu and inspector. Folders are native disclosure rows.
struct ImportBrowser: View {
    @Environment(\.interfaceStyle) private var style
    @Environment(\.defaultMinListRowHeight) private var rowHeight
    @Environment(\.controlSize) private var controlSize
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.interfaceMotion) private var motion
    @StateObject private var results = BrowserResults()
    @State private var columns = TableColumnCustomization<LedgerProjection.Row>()
    let presentation: BrowserPresentation?

    private var compact: Bool { presentation == .compact }
    private var isLedger: Bool { state.screen == .history }

    private var input: BrowserInput {
        BrowserInput(model: model, state: state)
    }
    private var snapshot: LedgerProjection { results.snapshot(for: state.screen) }
    private var selection: LedgerProjection.Selection { snapshot.selection(for: state.selected) }
    private var selectedFile: ImportLedgerRecord? {
        guard state.selected.count == 1, case .file(let id) = state.selected.first else { return nil }
        return snapshot.record(id)
    }
    private var editable: Bool { results.canEdit(model: model, state: state) }

    private func inspectorPresentation(_ style: BrowserPresentation) -> Binding<Bool> {
        Binding(
            get: { state.inspector && presentation == style && (style == .regular || state.sheet == nil) },
            set: { if presentation == style { state.inspector = $0 } }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if state.screen == .queue { QueueHeading() }
            GeometryReader { space in
                let layout = BrowserColumns(width: space.size.width)
                table(layout, nameLimit: layout.nameLimit(in: space.size.width))
                    // AppKit can keep stale cell widths after hiding a column.
                    // Only rebuild at a change of columns, never on each pixel.
                    .id(layout)
                    .frame(width: space.size.width, height: space.size.height)
                    .font(style == .classic ? .system(size: 14) : nil)
                    .environment(\.defaultMinListRowHeight, style == .classic ? max(28, rowHeight) : rowHeight)
                    .alternatingRowBackgrounds(snapshot.rows.isEmpty ? .disabled : .enabled)
                    .overlay { placeholder }
            }
            footer
        }
        .inspector(isPresented: inspectorPresentation(.regular)) {
            ImportInspector(file: selectedFile, count: selection.all.count)
                .inspectorColumnWidth(min: 244, ideal: 282, max: 440)
        }
        .onChange(of: state.screen) { results.confirmation = nil }
        .onChange(of: state.sheet?.id) {
            if compact && state.sheet != nil { state.inspector = false }
        }
        .sheet(isPresented: inspectorPresentation(.compact)) {
            VStack(spacing: 0) {
                SheetHeader(title: String(localized: "文件信息")) { state.inspector = false }
                ImportInspector(file: selectedFile, count: selection.all.count)
            }
            .frame(minWidth: 380, idealWidth: 420, minHeight: 320, idealHeight: 420)
        }
        .toolbar { tools }
        .searchable(text: $state.query.text, placement: .toolbar, prompt: Text("搜索"))
        .task(id: input) { await results.update(from: model, state: state, input: input) }
        .alert(item: $results.confirmation) { change in
            results.confirm(change, model: model, state: state)
        }
    }

    private func table(_ tableLayout: BrowserColumns, nameLimit: CGFloat) -> some View {
        Table(snapshot.rows, children: \.children, selection: $state.selected,
              sortOrder: $state.query.ordering, columnCustomization: $columns) {
            TableColumn("名称", value: \.name) { row in
                HStack(spacing: 7) {
                    if row.record != nil {
                        Image(systemName: "film").foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "folder.fill").foregroundStyle(Color.accentColor)
                    }
                    Text(row.name)
                        .lineLimit(1).allowsTightening(true).truncationMode(.middle)
                }
                .help(row.record?.destinationRelativePath ?? row.name)
            }
            .width(min: 224, ideal: min(nameLimit, 290), max: nameLimit)
            .customizationID("file")
            TableColumn("状态", value: \.status) { row in
                if let record = row.record {
                    ReceiptStatus(file: record)
                } else if case .folder(let folder) = row.item {
                    Text(FileCount.text(folder.records.count)).foregroundStyle(.secondary)
                }
            }
            .width(min: 118, ideal: 124, max: 145)
            .customizationID("status")
            TableColumn("位置", value: \.location) { row in
                Text(row.location).lineLimit(1).truncationMode(.middle)
            }
            .width(min: 82, ideal: 102, max: 210)
            .customizationID("location")
            .defaultVisibility(tableLayout.location)
            TableColumn("大小", value: \.bytes) { row in
                if let record = row.record {
                    Text(FileSize.text(record.sourceByteCount)).monospacedDigit().lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .width(min: 74, ideal: 84, max: 104)
            .customizationID("size")
            .defaultVisibility(tableLayout.size)
            TableColumn("更新时间", value: \.updated) { row in
                if let record = row.record {
                    ReceiptDate(date: record.updatedAt)
                }
            }
            .width(min: 105, ideal: 145, max: 215)
            .customizationID("updated")
            .defaultVisibility(tableLayout.updated)
        }
        .contextMenu(forSelectionType: LedgerProjection.Item.ID.self) { ids in
            if !ids.isEmpty { actions(for: ids) }
        } primaryAction: { ids in
            if ids.count == 1, case .file(let id) = ids.first, let file = snapshot.record(id) {
                model.reveal(file)
            }
        }
        .onDeleteCommand {
            if editable, !selection.all.isEmpty {
                results.confirmation = .init(ids: selection.all, remove: true, input: input)
            }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if snapshot.rows.isEmpty {
            if results.displayed != input {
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
        // Keep the shared actions in their own group. In a compact window
        // the filter sits by the count so switching pages can't resize search.
        if isLedger && !compact {
            ToolbarItem(placement: .primaryAction) {
                filterMenu
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if !compact { browserCommands }
            Menu("更多操作", systemImage: "ellipsis.circle") {
                if compact {
                    browserCommands
                    Divider()
                }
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
            .menuIndicator(style == .classic ? .hidden : .automatic)
            .help("更多操作")
            Toggle("文件信息", systemImage: "sidebar.right", isOn: $state.inspector.animation(motion.selection))
                .help("文件信息")
                .keyboardShortcut("i")
        }
    }

    private var filterMenu: some View {
        // A fixed-width symbol keeps the search field still when the ledger
        // appears, even with long localized filter names.
        Menu("筛选状态", systemImage: state.query.filter == .all
             ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
            Picker("筛选状态", selection: $state.query.filter) {
                ForEach(HistoryFilter.allCases, id: \.self) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.inline)
        }
        .labelStyle(.iconOnly)
        .fixedSize()
        .accessibilityValue(state.query.filter.title)
        .help(state.query.filter.title)
    }

    @ViewBuilder private var browserCommands: some View {
        Button("立即检查", systemImage: "arrow.clockwise", action: model.scanNow)
            .disabled(!model.canScan)
            .help("立即检查已挂载设备")
            .keyboardShortcut("r")
        Toggle("按文件夹分组", systemImage: "folder", isOn: Binding(
            get: { state.query.order == .folders },
            set: { grouped in
                state.query.ordering = grouped ? [] : [.init(\.updated, order: .reverse)]
            }
        ))
        .help("按文件夹分组")
        .keyboardShortcut("g", modifiers: [.command, .control])
    }

    @ViewBuilder
    private func actions(for ids: Set<LedgerProjection.Item.ID>) -> some View {
        let group = snapshot.selection(for: ids)
        if ids.count == 1, case .file(let id) = ids.first, let file = snapshot.record(id) {
            Button("在访达中显示", systemImage: "magnifyingglass") { model.reveal(file) }
            Button("文件信息", systemImage: "info.circle") {
                state.selected = ids
                withAnimation(motion.selection) { state.inspector = true }
            }
            Divider()
        }
        if !group.retry.isEmpty {
            Button("请求重传…", systemImage: "arrow.clockwise") {
                results.confirmation = .init(ids: group.retry, remove: false, input: input)
            }
            .disabled(!editable)
        }
        if !group.cancel.isEmpty {
            Button("取消重传", systemImage: "xmark.circle") { model.cancelRetransfer(recordIDs: group.cancel) }
                .disabled(!editable)
        }
        Button("移除记录…", systemImage: "minus.circle", role: .destructive) {
            results.confirmation = .init(ids: group.all, remove: true, input: input)
        }
        .disabled(!editable || group.all.isEmpty)
    }

    private var footer: some View {
        HStack(spacing: compact ? 8 : 12) {
            if isLedger && compact { filterMenu }
            Group {
                if selection.all.isEmpty {
                    Text(FileCount.text(snapshot.visible.count))
                } else {
                    Text("已选择 \(selection.all.count) 个文件")
                }
            }
            .lineLimit(1).layoutPriority(1)
            .foregroundStyle(.secondary)
            if let file = selectedFile {
                Text(file.checkDescription).lineLimit(1).help(file.checkDescription)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("在访达中显示") { model.reveal(file) }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .fixedSize()
            } else if !selection.all.isEmpty {
                Spacer()
                Menu("所选文件") { actions(for: state.selected) }
                    .fixedSize()
            } else {
                Spacer()
                if !model.isWorking {
                    Text(model.allQueueDestinationsOffline
                         ? String(localized: "目标离线") : model.statusText).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(.secondary).help(model.detailText)
                }
            }
        }
        .controlSize(style == .classic ? .small : controlSize)
        .padding(.horizontal, 16)
        .frame(minHeight: 36)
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
        .monospacedDigit().lineLimit(1)
        .help(date.formatted(date: .long, time: .standard))
        .accessibilityLabel(date.formatted(date: .long, time: .standard))
    }
}
