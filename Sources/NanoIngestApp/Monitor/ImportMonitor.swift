import SwiftUI
import NanoIngestCore

/// The home page never starts a scan as a side effect of navigation.
struct ImportMonitor: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        GeometryReader { space in
            let compact = space.size.height < 658
            ScrollView {
                Group {
                    if model.showsTransfer {
                        TransferOverview()
                    } else {
                        EverydayOverview()
                    }
                }
                .environment(\.compactOverview, compact)
                .frame(maxWidth: 1080)
                .padding(.horizontal, 20)
                .padding(.vertical, compact ? 16 : 26)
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
                        .disabled(model.blockingIssue != nil)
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

private struct TransferOverview: View {
    @Environment(\.compactOverview) private var compact
    @EnvironmentObject private var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 16 : 27) {
            SessionHeader()
            if let profile = model.primaryProfile {
                DevicePath(profile: profile)
            }
            SessionSummary()
            AttentionList()
        }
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
    @Environment(\.compactOverview) private var compact
    let symbol: String
    var color: Color = .accentColor
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .frame(width: 24)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(title).font(.system(size: 16, weight: .medium))
            Spacer(minLength: 12)
            Text(value).font(.system(size: 16))
                .foregroundStyle(.primary.opacity(0.85))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(2).truncationMode(.middle)
        }
        .frame(minHeight: compact ? 39 : 47)
        .accessibilityElement(children: .combine)
    }
}

struct SectionHeading: View {
    let title: String
    var link: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.system(size: 21, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let action, let link {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(link).font(.system(size: 15, weight: .medium))
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.link)
            }
        }
    }
}
