import SwiftUI
import NanoIngestCore

/// The home page never starts a scan as a side effect of navigation.
struct ImportMonitor: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        GeometryReader { space in
            let compact = space.size.height < 658 || space.size.width < 800
            ScrollView {
                OverviewContent(live: model.showsTransfer)
                .environment(\.compactOverview, compact)
                .frame(maxWidth: 1080)
                .padding(.horizontal, 20)
                .padding(.vertical, compact ? 16 : 30)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: model.scanNow) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16)).accessibilityHidden(true)
                        Text("立即检查").font(.system(size: 15, weight: .medium))
                    }
                    .padding(.horizontal, 7)
                }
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

extension EnvironmentValues {
    var compactOverview: Bool {
        get { self[CompactOverviewKey.self] }
        set { self[CompactOverviewKey.self] = newValue }
    }
}

/// The route stays mounted in both layouts. Give its endpoints one continuous
/// trajectory while the surrounding controls change, including on interruption.
private struct OverviewContent: View {
    @Environment(\.compactOverview) private var compact
    @Environment(\.interfaceMotion) private var motion
    @EnvironmentObject private var model: AppModel
    let live: Bool

    var body: some View {
        let spacing: CGFloat = live ? (compact ? 16 : 27) : (compact ? 15 : 24)
        VStack(alignment: .leading, spacing: spacing) {
            // Pass values into the departing views so their last frame survives
            // clearing the model's progress and starting a subsequent scan.
            if live, let sample = model.currentRoute {
                SessionHeader(sample: sample, rate: model.statistics.rate,
                              resuming: model.statistics.resuming, recording: model.progress == nil)
                    .transition(motion.reveal)
            } else {
                OverviewHeading().transition(motion.reveal)
            }
            if let profile = model.primaryProfile {
                SetupCard(profile: profile, live: live)
                    .zIndex(1)
            }
            if live {
                VStack(alignment: .leading, spacing: spacing) {
                    SessionSummary(stats: model.statistics)
                    AttentionList()
                }
                .transition(motion.reveal)
            } else {
                OverviewLibrary().transition(motion.reveal)
            }
        }
        .padding(.horizontal, live ? 0 : 5)
        .animation(motion.layout, value: live)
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
    var count: Int? = nil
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
            Spacer(minLength: 12)
            Text(value).font(.system(size: compact ? 16 : 18))
                .foregroundStyle(.primary.opacity(0.85))
                .countChange(count ?? 0)
                .multilineTextAlignment(.trailing)
                .lineLimit(2).truncationMode(.middle)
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
