import SwiftUI
import NanoIngestCore

struct ImportWindow: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.displayScale) private var displayScale

    var subtitle: String? = nil

    private var title: String {
        state.screen.displayTitle(transferring: model.showsTransfer)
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
        .immediateTitle()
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
                    ForEach(Workspace.workItems, id: \.self) { item($0) }
                    heading(String(localized: "管理")).padding(.top, 16)
                    ForEach(Workspace.managementItems, id: \.self) { item($0) }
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
                Text(screen.displayTitle(transferring: model.showsTransfer))
                    .font(.system(size: 17, weight: active ? .medium : .regular))
                    .immediateTitle()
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
    @EnvironmentObject private var state: LibraryState
    @Environment(\.interfaceMotion) private var motion
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Button {
                state.preferences(.general)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20))
                        .foregroundStyle(state.settingsSelected ? Color.accentColor : .primary.opacity(0.75))
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text("设置")
                        .font(.system(size: 17, weight: state.settingsSelected ? .medium : .regular))
                }
                .padding(.horizontal, 11)
                .frame(maxWidth: .infinity, minHeight: 39, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(state.settingsSelected ? .isSelected : [])
            .help("偏好设置")
            Button {
                state.sheet = .access
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 20))
                    .frame(width: 39, height: 39)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("帮助与权限")
            .help("帮助与权限")
            .keyboardShortcut("/", modifiers: .command)
        }
        // Both buttons share the row highlight but keep separate click and keyboard actions.
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(state.settingsSelected ? Color.accentColor.opacity(0.17)
                      : Color.primary.opacity(hovering ? 0.065 : 0))
                .animation(motion.hover, value: hovering)
                .animation(motion.feedback, value: state.settingsSelected)
        }
        .onHover { hovering = $0 }
        .padding(.bottom, 17)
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
