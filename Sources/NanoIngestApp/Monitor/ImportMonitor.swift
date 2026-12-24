import SwiftUI
import NanoIngestCore

/// The home page never starts a scan as a side effect of navigation.
struct ImportMonitor: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        GeometryReader { space in
            let layout = OverviewLayout(size: space.size)
            ScrollView {
                OverviewContent(live: model.showsTransfer, spacing: layout.spacing)
                    .environment(\.overviewColumns, layout.columns)
                    .frame(maxWidth: 1080)
                    .padding(.horizontal, layout.inset)
                    .padding(.vertical, layout.spacing)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("立即检查", systemImage: "arrow.clockwise", action: model.scanNow)
                    .labelStyle(.titleAndIcon)
                    .help("立即检查已挂载设备")
                    .keyboardShortcut("r")
                    .disabled(!model.canScan)
            }
            if #available(macOS 26, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button("打开目标文件夹", systemImage: "folder") {
                    if let profile = model.primaryProfile { model.reveal(profile.destination) }
                }
                .disabled(model.primaryProfile?.destination.isConfigured != true)
                .help("打开目标文件夹")
                Menu("更多操作", systemImage: "slider.horizontal.3") {
                    Toggle("接入相机时自动导入", isOn: $model.configuration.importOnConnect)
                        .disabled(!model.canToggleAutomaticImport)
                    if let profile = model.primaryProfile {
                        Button("编辑规则", systemImage: "slider.horizontal.3") { state.editRule(profile.id) }
                    }
                    Button("存储设置…", systemImage: "externaldrive") { state.preferences(.storage) }
                    Divider()
                    Button("运行日志", systemImage: "waveform.path.ecg") { state.sheet = .activity }
                    Button("检查访问权限…", systemImage: "checkmark.shield") { state.sheet = .access }
                }
                .menuIndicator(.hidden)
                .help("更多操作")
            }
        }
    }
}

/// A shorter window tightens whitespace without changing type, file columns
/// or the horizontal alignment of the source and destination.
struct OverviewLayout {
    let columns: OverviewColumns
    let spacing: CGFloat

    init(size: CGSize) {
        columns = OverviewColumns(width: size.width)
        spacing = min(20, max(12, 12 + (size.height - 490) / 24))
    }

    var inset: CGFloat { columns == .single ? 14 : 20 }
}

/// Use the actual detail pane, not the screen or the current device names.
/// A short but wide window can still display both columns.
enum OverviewColumns: EnvironmentKey {
    case single, splitRoute, splitAll
    static let defaultValue: Self = .splitAll

    init(width: CGFloat) {
        // Leave space for two endpoints with their permission labels, then
        // for a readable filename and status alongside the queue panel.
        if width < 600 { self = .single }
        else if width < 720 { self = .splitRoute }
        else { self = .splitAll }
    }
}

extension EnvironmentValues {
    var overviewColumns: OverviewColumns {
        get { self[OverviewColumns.self] }
        set { self[OverviewColumns.self] = newValue }
    }
}

/// A connection updates the heading and the two endpoints in place. Switch
/// layouts together on the first sample so the route never covers the gauge.
private struct OverviewContent: View {
    @EnvironmentObject private var model: AppModel
    let live: Bool
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if live, let sample = model.currentRoute {
                SessionHeader(sample: sample, rate: model.statistics.rate,
                              resuming: model.statistics.resuming, recorded: model.progress == nil)
                    .padding(.bottom, spacing)
                    .transition(.identity)
            } else {
                OverviewHeading()
                    .transition(.identity)
            }
            if let profile = model.primaryProfile {
                SetupCard(profile: profile, live: live)
                    .padding(.bottom, spacing)
            }
            if live {
                VStack(alignment: .leading, spacing: spacing) {
                    SessionSummary(stats: model.statistics)
                    AttentionList()
                }
                .transition(.identity)
            } else {
                OverviewLibrary()
                    .transition(.identity)
            }
        }
    }
}

extension View {
    func overviewPanel() -> some View {
        background(Color(nsColor: .quaternaryLabelColor).opacity(0.34),
                   in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct SummaryBlock<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 3)
            .overviewPanel()
    }
}

struct SummaryLabel: View {
    @Environment(\.interfaceMotion) private var motion
    let symbol: String
    var color: Color = .accentColor
    let title: String
    let value: String
    var confirmed = false

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if motion.reduced {
                    Image(systemName: symbol)
                } else {
                    Image(systemName: symbol)
                        .symbolEffect(.bounce, options: .nonRepeating, value: confirmed)
                }
            }
            .font(.title2.weight(.semibold))
            .frame(width: 24)
            .foregroundStyle(color)
            .accessibilityHidden(true)
            Text(title).font(.workspaceBody.weight(.medium)).fixedSize()
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value).font(.workspaceBody)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 39)
        .accessibilityElement(children: .combine)
    }
}

struct SectionHeading: View {
    let title: String
    var link: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let action, let link {
                Button(link, action: action).buttonStyle(.link).fixedSize()
            }
        }
    }
}
