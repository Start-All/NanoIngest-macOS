import SwiftUI
import NanoIngestCore

/// The home page never starts a scan as a side effect of navigation.
struct ImportMonitor: View {
    @Environment(\.interfaceStyle) private var style
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        GeometryReader { space in
            let layout = OverviewLayout(size: space.size)
            ScrollView {
                OverviewContent(live: model.showsTransfer)
                    .environment(\.overviewLayout, layout)
                    .frame(maxWidth: 1080)
                    .padding(.horizontal, layout.inset)
                    .padding(.vertical, layout.verticalInset)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: model.scanNow) {
                    if style == .classic {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 16)).accessibilityHidden(true)
                            Text("立即检查").font(.system(size: 15, weight: .medium))
                        }
                        .padding(.horizontal, 7)
                    } else {
                        Label("立即检查", systemImage: "arrow.clockwise")
                    }
                }
                .help("立即检查已挂载设备")
                .keyboardShortcut("r")
                .disabled(!model.canScan)
            }
            if #available(macOS 26, *), style == .classic {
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
                .menuIndicator(style == .classic ? .hidden : .automatic)
                .help("更多操作")
            }
        }
    }
}

/// A shorter window tightens whitespace without changing type, file columns
/// or the horizontal alignment of the source and destination.
struct OverviewLayout: EnvironmentKey, Equatable {
    static let defaultValue = OverviewLayout(size: ImportWindowLayout.preferred)
    let columns: OverviewColumns
    let compact: Bool
    let spacing: CGFloat
    let verticalInset: CGFloat

    init(size: CGSize) {
        columns = OverviewColumns(width: size.width)
        // Keep the two-column layout usable before there is room for the
        // larger type, wider queue panel and full-size transfer readout.
        compact = size.width < 820
        let room = min(1, max(0, (size.height - 480) / 205))
        spacing = 12 + (compact ? 4 : 12) * room
        verticalInset = 12 + (compact ? 4 : 18) * room
    }

    var inset: CGFloat { columns == .single ? 14 : 20 }
    var cardInset: CGFloat { compact ? 16 : 20 }
    var cardTitle: Font { .system(size: compact ? 18 : 21, weight: .semibold) }
    var caption: Font { .system(size: compact ? 13 : 15) }
    var detail: Font { .system(size: compact ? 14 : 16) }
    var summaryText: Font { .system(size: compact ? 15 : 18) }
    var summaryIconWidth: CGFloat { compact ? 26 : 32 }
}

/// Use the actual detail pane, not the screen or the current device names.
/// A short but wide window can still display both columns.
enum OverviewColumns {
    case single, splitRoute, splitAll

    init(width: CGFloat) {
        // Leave space for two endpoints with their permission labels, then
        // for a readable filename and status alongside the queue panel.
        if width < 600 { self = .single }
        else if width < 720 { self = .splitRoute }
        else { self = .splitAll }
    }
}

extension EnvironmentValues {
    var overviewLayout: OverviewLayout {
        get { self[OverviewLayout.self] }
        set { self[OverviewLayout.self] = newValue }
    }
}

/// A connection updates the heading and the two endpoints in place. Switch
/// layouts together on the first sample so the route never covers the gauge.
private struct OverviewContent: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.overviewLayout) private var layout
    let live: Bool
    private var spacing: CGFloat { layout.spacing }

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
        .padding(.horizontal, live || layout.compact ? 0 : 5)
    }
}

extension View {
    func overviewPanel(live: Bool = false) -> some View {
        let border = RoundedRectangle(cornerRadius: live ? 12 : 13, style: .continuous)
        let fill = live ? Color(nsColor: .quaternaryLabelColor).opacity(0.34)
                        : Color(nsColor: .controlBackgroundColor)
        return background(fill)
            .clipShape(border)
            .overlay(border.strokeBorder(Color(nsColor: .separatorColor).opacity(live ? 0 : 0.86), lineWidth: 0.8))
    }
}

struct SummaryBlock<Content: View>: View {
    @Environment(\.overviewLayout) private var layout
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, layout.compact ? 16 : 18)
            .padding(.vertical, 3)
            .overviewPanel()
    }
}

struct SummaryLabel: View {
    @Environment(\.overviewLayout) private var layout
    @Environment(\.interfaceMotion) private var motion
    let symbol: String
    var color: Color = .accentColor
    let title: String
    let value: String
    var confirmed = false

    var body: some View {
        HStack(spacing: layout.compact ? 12 : 14) {
            Group {
                if motion.reduced {
                    Image(systemName: symbol)
                } else {
                    Image(systemName: symbol)
                        .symbolEffect(.bounce, options: .nonRepeating, value: confirmed)
                }
            }
            .font(.system(size: layout.compact ? 21 : 27, weight: .semibold))
            .frame(width: layout.summaryIconWidth)
            .foregroundStyle(color)
            .accessibilityHidden(true)
            Text(title).font(layout.summaryText.weight(.medium)).fixedSize()
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value).font(layout.summaryText)
                    .foregroundStyle(.primary.opacity(0.85))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: layout.compact ? 39 : 47)
        .accessibilityElement(children: .combine)
    }
}

struct SectionHeading: View {
    @Environment(\.interfaceStyle) private var style
    @Environment(\.overviewLayout) private var layout
    let title: String
    var link: String? = nil
    var inCard = false
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title)
                .font(inCard ? layout.cardTitle : .system(size: layout.compact ? 21 : 24, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let action, let link {
                Button(action: action) {
                    if style == .classic {
                        HStack(spacing: 4) {
                            Text(link).font(.system(size: layout.compact ? 14 : inCard ? 15 : 17, weight: .medium))
                            if !inCard {
                                Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                        }
                    } else {
                        Text(link)
                    }
                }
                .buttonStyle(.link).fixedSize()
            }
        }
    }
}
