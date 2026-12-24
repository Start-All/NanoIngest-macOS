import SwiftUI
import NanoIngestCore

/// The home page never starts a scan as a side effect of navigation.
struct ImportMonitor: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        GeometryReader { space in
            let compact = space.size.height < 658 || space.size.width < 800
            let columns = OverviewColumns(width: space.size.width)
            ScrollView {
                OverviewContent(live: model.showsTransfer)
                    .environment(\.compactOverview, compact)
                    .environment(\.overviewColumns, columns)
                    .frame(maxWidth: 1080)
                    .padding(.horizontal, columns == .single ? 12 : 20)
                    .padding(.vertical, compact ? 16 : 30)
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

private struct CompactOverviewKey: EnvironmentKey {
    static let defaultValue = false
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

    var compactOverview: Bool {
        get { self[CompactOverviewKey.self] }
        set { self[CompactOverviewKey.self] = newValue }
    }
}

/// A connection updates the heading and the two endpoints in place. Switch
/// layouts together on the first sample so the route never covers the gauge.
private struct OverviewContent: View {
    @Environment(\.compactOverview) private var compact
    @EnvironmentObject private var model: AppModel
    let live: Bool

    var body: some View {
        let spacing: CGFloat = compact ? 16 : 24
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
        .padding(.horizontal, live ? 0 : 5)
    }
}

extension View {
    func overviewPanel() -> some View {
        let border = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return background(Color(nsColor: .controlBackgroundColor))
            .clipShape(border)
            .overlay(border.strokeBorder(Color(nsColor: .separatorColor).opacity(0.86), lineWidth: 0.8))
    }
}

struct SummaryBlock<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 18)
            .padding(.vertical, 3)
            .overviewPanel()
    }
}

struct SummaryLabel: View {
    @Environment(\.interfaceMotion) private var motion
    @Environment(\.compactOverview) private var compact
    let symbol: String
    var color: Color = .accentColor
    let title: String
    let value: String
    var confirmed = false

    var body: some View {
        HStack(spacing: compact ? 12 : 14) {
            Group {
                if motion.reduced {
                    Image(systemName: symbol)
                } else {
                    Image(systemName: symbol)
                        .symbolEffect(.bounce, options: .nonRepeating, value: confirmed)
                }
            }
            .font(.system(size: compact ? 21 : 27, weight: .semibold))
            .frame(width: compact ? 26 : 32)
            .foregroundStyle(color)
            .accessibilityHidden(true)
            Text(title).font(.system(size: compact ? 16 : 18, weight: .medium))
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value).font(.system(size: compact ? 16 : 18))
                    .foregroundStyle(.primary.opacity(0.85))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: compact ? 39 : 47)
        .accessibilityElement(children: .combine)
    }
}

struct SectionHeading: View {
    @Environment(\.compactOverview) private var compact
    let title: String
    var link: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.system(size: compact ? 21 : 24, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let action, let link {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(link).font(.system(size: compact ? 15 : 17, weight: .medium))
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.link)
            }
        }
    }
}
