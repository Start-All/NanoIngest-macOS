import SwiftUI
import NanoIngestCore

struct ImportWindow: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.displayScale) private var displayScale

    var subtitle: String? = nil

    private var title: String {
        state.screen == .monitor && model.showsTransfer ? String(localized: "自动导入") : state.screen.title
    }

    var body: some View {
        NavigationSplitView {
            WorkspaceSidebar()
                .navigationSplitViewColumnWidth(min: 194, ideal: 215, max: 280)
                .anchorPreference(key: SidebarBounds<WorkspaceSidebar>.self, value: .bounds) { $0 }
        } detail: {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .font(.system(size: 15))
                .navigationTitle(title)
                .toolbar {
                    if #available(macOS 26, *) {
                        ToolbarItem(placement: .navigation) { windowHeading }
                            .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .navigation) { windowHeading }
                    }
                    ToolbarItem(placement: .navigation) { Spacer() }
                }
        }
        // The title bar, glass and divider extend beyond the sidebar's content.
        // Round their shared edge without clipping the native toolbar or hit area.
        .overlayPreferenceValue(SidebarBounds<WorkspaceSidebar>.self) { bounds in
            GeometryReader { proxy in
                if let bounds, proxy[bounds].width > 0, proxy[bounds].maxX > 0 {
                    let panel = UnevenRoundedRectangle(bottomTrailingRadius: 18, topTrailingRadius: 18)
                    Rectangle().subtracting(panel)
                        .fill(Color(nsColor: .textBackgroundColor))
                        // Cover the one-pixel divider tip at each corner.
                        .frame(width: proxy[bounds].maxX + 1 / displayScale)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(minWidth: 900, minHeight: 586)
        .sheet(item: $state.sheet) { sheet in
            switch sheet {
            case .access: AccessView()
            case .activity:
                DetailSheet(title: String(localized: "运行日志")) { ActivityLog() }
            case .camera(let id):
                DetailSheet(title: String(localized: "设备信息")) { CameraDetails(id: id) }
            }
        }
        .modifier(ErrorAlert())
    }

    private var windowHeading: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 23, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(1)
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .padding(.leading, 13)
    }

    @ViewBuilder private var page: some View {
        switch state.screen {
        case .monitor: ImportMonitor()
        case .queue, .history: ImportBrowser().id(state.screen)
        case .rules: RuleSettings()
        case .preferences: PreferencesView()
        }
    }
}

/// Keep the full pane and the selected row in separate coordinate anchors.
private struct SidebarBounds<Element>: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct WorkspaceSidebar: View {
    @EnvironmentObject private var state: LibraryState
    @EnvironmentObject private var model: AppModel

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hover: Workspace?
    @Environment(\.interfaceMotion) private var motion
    private var accent: Color { .accentColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    heading(String(localized: "工作区"))
                    item(.monitor)
                    item(.history)
                    item(.queue)
                    heading(String(localized: "管理")).padding(.top, 16)
                    item(.rules)
                    item(.preferences)
                }
                .backgroundPreferenceValue(SidebarBounds<Workspace>.self) { selected in
                    GeometryReader { proxy in
                        if let selected {
                            let rect = proxy[selected]
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(accent.opacity(0.17))
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                                .animation(motion.selection, value: state.screen)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .scrollIndicators(.hidden)
            SidebarFooter()
        }
        .padding(.horizontal, 11)
        .padding(.top, 14)
        .background {
            if !reduceTransparency {
                Color.blue.opacity(scheme == .dark ? 0.055 : 0.083).ignoresSafeArea()
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 11).padding(.bottom, 4).padding(.top, 7)
            .accessibilityAddTraits(.isHeader)
    }

    private func item(_ screen: Workspace) -> some View {
        let active = screen == state.screen
        let icon = screen == .monitor && model.showsTransfer ? "arrow.down.circle.fill" : screen.symbol
        return Button {
            state.navigate(screen)
        } label: {
            HStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .regular))
                    .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                    .animation(motion.feedback, value: icon)
                    .foregroundStyle(active ? accent : Color.primary.opacity(0.75)).frame(width: 24)
                    .padding(.trailing, 12)
                    .accessibilityHidden(true)
                Text(screen.title)
                    .font(.system(size: 17, weight: active ? .medium : .regular))
                    .allowsTightening(true)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if screen == .queue && !model.library.queued.isEmpty {
                    Text(model.library.queued.count.formatted()).font(.system(size: 15)).fixedSize()
                        .countChange(model.library.queued.count)
                        .foregroundStyle(.secondary)
                        .transition(motion.badge)
                }
            }
            .animation(motion.feedback, value: screen == .queue && model.library.queued.isEmpty)
            .padding(.horizontal, 11)
            .frame(height: 39)
            .foregroundStyle(Color.primary)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                shape.fill(.primary.opacity(!active && hover == screen ? 0.065 : 0))
                    .animation(motion.hover, value: hover == screen)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .anchorPreference(key: SidebarBounds<Workspace>.self, value: .bounds) { active ? $0 : nil }
        .onHover { if $0 { hover = screen } else if hover == screen { hover = nil } }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct SidebarFooter: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                state.sheet = .access
            } label: {
                Label("帮助与权限", systemImage: "questionmark.circle")
                    .font(.system(size: 16))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("/", modifiers: .command)
            Divider()
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Circle().fill(status.1).frame(width: 7, height: 7)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.0).font(.system(size: 14, weight: .medium)).lineLimit(2)
                    Text(verbatim: "v\(version)  ·  Preview")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 20)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
    }

    private var status: (String, Color) {
        if model.blockingIssue != nil || model.activity == .issue { return (String(localized: "需要处理"), .orange) }
        if model.isWorking { return (model.menuStatus, .accentColor) }
        if model.needsPairing { return (String(localized: "等待设置"), .orange) }
        if !model.configuration.importOnConnect || model.automaticRules.isEmpty { return (String(localized: "已暂停"), .secondary) }
        if !model.library.queued.isEmpty { return (String(localized: "等待补传"), .orange) }
        return (String(localized: "自动导入已开启"), .green)
    }
}

private struct DetailSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(18)
            Divider()
            content()
        }
        .frame(width: 612, height: 506)
        .modifier(ErrorAlert())
    }
}

extension AppModel {
    func attached(to rule: IngestProfile) -> VolumeDescriptor? {
        guard rule.source.authorizationFolder.isConfigured else { return nil }
        var match = rule
        match.enabled = true
        return mountedVolumes.first(where: match.matches)
    }
}
