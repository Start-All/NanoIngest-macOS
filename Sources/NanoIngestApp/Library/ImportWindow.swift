import SwiftUI
import NanoIngestCore

enum ImportWindowLayout {
    static let minimum = CGSize(width: 680, height: 470)
    static let preferred = CGSize(width: 1120, height: 744)

    static func initialSize(in available: CGSize) -> CGSize {
        // Leave room around the window on smaller displays, excluding the Dock and menu bar.
        CGSize(width: max(minimum.width, min(preferred.width, available.width - 48)),
               height: max(minimum.height, min(preferred.height, available.height - 48)))
    }
}

/// Only restore a sidebar that was hidden by a resize. Manual choices within
/// the current width range survive further resizing and page changes.
struct SidebarPresentation {
    enum Width: Equatable {
        case narrow, intermediate, wide

        init(_ width: CGFloat) {
            if width > 0 && width < 800 { self = .narrow }
            else if width >= 860 { self = .wide }
            else { self = .intermediate }
        }
    }

    private(set) var visibility: NavigationSplitViewVisibility = .all
    private var isNarrow = false
    private var restoreSidebar = false

    mutating func resize(to width: Width) {
        switch width {
        case .narrow where !isNarrow:
            isNarrow = true
            restoreSidebar = visibility != .detailOnly
            visibility = .detailOnly
        case .wide where isNarrow:
            isNarrow = false
            if restoreSidebar { visibility = .all }
            restoreSidebar = false
        default: break
        }
    }

    mutating func select(_ value: NavigationSplitViewVisibility) {
        guard value != visibility else { return }
        restoreSidebar = false
        visibility = value
    }
}

struct ImportWindow: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @AppStorage(InterfaceStyle.storageKey) private var style = InterfaceStyle.defaultValue
    @Environment(\.displayScale) private var displayScale
    @State private var sidebar = SidebarPresentation()
    @State private var browserPresentation: BrowserPresentation?

    var sampleLabel: String?
    // The Sonoma host predates toolbar(removing: .title).
    var legacyTitleVisibility: ((NSWindow.TitleVisibility) -> Void)?

    private var title: String {
        state.screen.displayTitle(transferring: model.showsTransfer)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: Binding(
            get: { sidebar.visibility }, set: { sidebar.select($0) }
        )) {
            WorkspaceSidebar()
                // Leave room for the selected “Storage & Network” label at
                // the standard sidebar size without replacing the system font.
                .navigationSplitViewColumnWidth(min: 192, ideal: 215, max: 280)
                .anchorPreference(key: SidebarBounds.self, value: .bounds) { style == .classic ? $0 : nil }
        } detail: {
            // Keep measuring the whole detail pane, even on non-browser pages.
            // The toolbar then has the right layout before the ledger appears.
            ZStack { page }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: BrowserPresentation?.self) {
                    BrowserPresentation(width: $0.size.width, previous: browserPresentation)
                } action: { if let value = $0 { browserPresentation = value } }
                // Keep the title change local to the native title bar. Transfers
                // and the inspector keep their own animation transactions.
                .transaction({ $0.animation = nil }) {
                    $0.navigationTitle(title)
                }
                .toolbar(removing: removedTitle)
                .toolbar {
                    if #unavailable(macOS 15) {
                        // The Sonoma window uses NSHostingController without the SwiftUI scene commands.
                        ToolbarItem(placement: .navigation) {
                            Button {
                                sidebar.select(sidebar.visibility == .detailOnly ? .all : .detailOnly)
                            } label: {
                                Label(sidebar.visibility == .detailOnly
                                      ? String(localized: "显示边栏") : String(localized: "隐藏边栏"),
                                      systemImage: "sidebar.left")
                            }
                            .keyboardShortcut("s", modifiers: [.command, .control])
                        }
                    }
                    if style == .classic {
                        if #available(macOS 26, *) {
                            ToolbarItem(placement: .navigation) { classicHeading }
                                .sharedBackgroundVisibility(.hidden)
                        } else {
                            ToolbarItem(placement: .navigation) { classicHeading }
                        }
                        ToolbarItem(placement: .navigation) { Spacer() }
                    }
                }
        }
        .overlayPreferenceValue(SidebarBounds.self) { bounds in
            if style == .classic, let bounds {
                GeometryReader { proxy in
                    let edge = proxy[bounds].maxX
                    if edge > 0 && proxy[bounds].width > 0 {
                        // Round the inner edge only. The native divider and
                        // toolbar toggle remain accessible at every width.
                        let panel = UnevenRoundedRectangle(bottomTrailingRadius: 18, topTrailingRadius: 18)
                        Rectangle().subtracting(panel)
                            .fill(Color(nsColor: .textBackgroundColor))
                            .frame(width: edge + 1 / displayScale)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(minWidth: ImportWindowLayout.minimum.width, minHeight: ImportWindowLayout.minimum.height)
        .onGeometryChange(for: SidebarPresentation.Width.self) {
            SidebarPresentation.Width($0.size.width)
        } action: { sidebar.resize(to: $0) }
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
        .environment(\.interfaceStyle, style)
        .onChange(of: style, initial: true) {
            legacyTitleVisibility?(style == .classic ? .hidden : .visible)
        }
    }

    private var removedTitle: ToolbarDefaultItemKind? {
        if #available(macOS 15, *), style == .classic { return .title }
        return nil
    }

    private var classicTitleInset: CGFloat {
        guard sidebar.visibility != .detailOnly else { return 0 }
        // Without trailing actions AppKit places the title at the divider.
        if case .preferences = state.screen { return 28 }
        return 13
    }

    private var classicHeading: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(browserPresentation == .compact ? .title2.bold() : .system(size: 23, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            if let sampleLabel {
                Text(sampleLabel).font(.callout).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: sampleLabel != nil, vertical: false)
        .padding(.leading, classicTitleInset)
        .immediateTitle()
    }

    @ViewBuilder private var page: some View {
        switch state.screen {
        case .monitor: ImportMonitor()
        case .queue, .history: ImportBrowser(presentation: browserPresentation)
        case .rules: RuleSettings()
        case .preferences: PreferencesView(interfaceStyle: $style)
        }
    }
}

private struct SidebarBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct WorkspaceSidebar: View {
    @Environment(\.interfaceStyle) private var style

    var body: some View {
        switch style {
        case .native: NativeSidebar()
        case .classic: ClassicSidebar()
        }
    }
}

private struct NativeSidebar: View {
    @EnvironmentObject private var state: LibraryState
    @EnvironmentObject private var model: AppModel

    private var selection: Binding<Workspace?> {
        Binding(get: { state.settingsSelected ? nil : state.screen }, set: { screen in
            if let screen, screen != state.screen { state.navigate(screen) }
        })
    }

    var body: some View {
        List(selection: selection) {
            Section("工作区") {
                ForEach(Workspace.workItems, id: \.self) { item($0) }
            }
            Section("管理") {
                ForEach(Workspace.managementItems, id: \.self) { item($0) }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
    }

    private func item(_ screen: Workspace) -> some View {
        let transferring = screen == .monitor && model.showsTransfer
        return Label(screen.displayTitle(transferring: transferring),
                     systemImage: transferring ? "arrow.down.circle.fill" : screen.symbol)
            .lineLimit(1)
            .immediateTitle()
            .badge(screen == .queue ? model.library.queued.count : 0)
            .tag(screen)
    }
}

private struct SidebarFooter: View {
    @EnvironmentObject private var state: LibraryState
    @Environment(\.sidebarRowSize) private var rowSize

    // Allow for the native list's vertical insets around the single pinned row.
    private var height: CGFloat {
        switch rowSize {
        case .small: return 50
        case .large: return 60
        default: return 54
        }
    }

    var body: some View {
        List(selection: Binding<PreferencePane?>(
            get: { state.settingsSelected ? .general : nil },
            set: { if $0 != nil { state.preferences(.general) } }
        )) {
            HStack {
                Label("设置", systemImage: "gearshape")
                Spacer(minLength: 4)
                Button {
                    state.sheet = .access
                } label: {
                    Image(systemName: "questionmark.circle")
                        .frame(minWidth: 24, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("帮助与权限")
                .help("帮助与权限")
                .keyboardShortcut("/", modifiers: .command)
            }
            .tag(PreferencePane.general)
        }
        .listStyle(.sidebar)
        .scrollDisabled(true)
        .frame(height: height)
    }
}

struct SheetHeader: View {
    let title: String
    let done: () -> Void

    var body: some View {
        HStack {
            Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            Button("完成", action: done).keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        Divider()
    }
}

private struct DetailSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: title) { dismiss() }
            content()
        }
        .frame(minWidth: 480, idealWidth: 612, minHeight: 348, idealHeight: 460)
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
