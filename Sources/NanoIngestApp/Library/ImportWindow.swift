import SwiftUI
import NanoIngestCore

extension Font {
    // Keep filenames and transfer details at the same reading size as the ledger.
    static let workspaceBody = Font.system(size: 14)
}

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
    @State private var sidebar = SidebarPresentation()
    @State private var browserPresentation: BrowserPresentation?

    var subtitle: String? = nil

    private var title: String {
        state.screen.displayTitle(transferring: model.showsTransfer)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: Binding(
            get: { sidebar.visibility }, set: { sidebar.select($0) }
        )) {
            WorkspaceSidebar()
                .navigationSplitViewColumnWidth(min: 176, ideal: 215, max: 280)
        } detail: {
            // Keep measuring the whole detail pane, even on non-browser pages.
            // The toolbar then has the right layout before the ledger appears.
            ZStack { page }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: BrowserPresentation?.self) {
                    BrowserPresentation(width: $0.size.width, previous: browserPresentation)
                } action: { if let value = $0 { browserPresentation = value } }
                .navigationTitle(title)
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
                    if #available(macOS 26, *) {
                        ToolbarItem(placement: .navigation) { windowHeading }
                            .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .navigation) { windowHeading }
                    }
                    ToolbarItem(placement: .navigation) { Spacer() }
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
    }

    private var windowHeading: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                if state.screen == .queue && browserPresentation == .compact {
                    // Reserve the localized ledger heading plus its filter
                    // (36 pt button and 4 pt gap) so search needn't expand.
                    Text(Workspace.history.title)
                        .padding(.trailing, 40)
                        .hidden()
                }
                Text(title).accessibilityAddTraits(.isHeader)
            }
            .font(browserPresentation == .compact ? .title2.weight(.semibold) : .system(size: 22, weight: .bold))
            .layoutPriority(1)
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize()
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: subtitle != nil, vertical: false)
        .padding(.leading, sidebar.visibility == .detailOnly ? 0 : 16)
        .immediateTitle()
    }

    @ViewBuilder private var page: some View {
        switch state.screen {
        case .monitor: ImportMonitor()
        case .queue, .history: ImportBrowser(presentation: browserPresentation)
        case .rules: RuleSettings()
        case .preferences: PreferencesView()
        }
    }
}

// Respect the system's sidebar size preference while keeping the symbol,
// label and pinned Settings row on the same baseline and scale.
private struct SidebarMetrics {
    let narrow: Bool
    let label: CGFloat
    let contentHeight: CGFloat
    var symbol: CGFloat { label + 3 }
    var heading: Font { .system(size: label - (narrow ? 1 : 2), weight: .semibold) }

    init(_ size: SidebarRowSize, narrow: Bool) {
        let preferred: CGFloat
        switch size {
        case .small: preferred = 14
        case .large: preferred = 19
        default: preferred = 17
        }
        // Keep row targets fixed when the divider moves. Reclaim horizontal
        // space for long localized names and the queue's native badge.
        self.narrow = narrow
        label = narrow ? max(13, preferred - 3) : preferred
        contentHeight = preferred * 2 + 1
    }
}

private struct SidebarLabel: View {
    let metrics: SidebarMetrics
    @Environment(\.backgroundProminence) private var prominence
    let title: String
    let symbol: String
    let selected: Bool

    var body: some View {
        HStack(spacing: metrics.narrow ? 6 : 10) {
            Image(systemName: symbol)
                .font(.system(size: metrics.symbol))
                .imageScale(.medium)
                .frame(width: metrics.symbol + (metrics.narrow ? 2 : 4))
                .foregroundStyle(prominence == .increased ? Color.primary :
                    selected ? .accentColor : .primary.opacity(0.75))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: metrics.label))
                .lineLimit(1).allowsTightening(true).minimumScaleFactor(0.8)
        }
        .padding(.leading, metrics.narrow ? 0 : 5)
        .frame(minHeight: metrics.contentHeight)
        .immediateTitle()
    }
}

struct WorkspaceSidebar: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.sidebarRowSize) private var rowSize
    @EnvironmentObject private var state: LibraryState
    @EnvironmentObject private var model: AppModel

    @State private var narrow = false
    private var metrics: SidebarMetrics { SidebarMetrics(rowSize, narrow: narrow) }

    private var selection: Binding<Workspace?> {
        Binding(get: { state.settingsSelected ? nil : state.screen }, set: { screen in
            if let screen, screen != state.screen { state.navigate(screen) }
        })
    }

    var body: some View {
        List(selection: selection) {
            Section {
                ForEach(Workspace.workItems, id: \.self) { item($0) }
            } header: {
                heading("工作区")
            }
            Section {
                ForEach(Workspace.managementItems, id: \.self) { item($0) }
            } header: {
                heading("管理")
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter(metrics: metrics) }
        .onGeometryChange(for: Bool.self) { $0.size.width < 210 } action: { narrow = $0 }
        .background { Color.blue.opacity(scheme == .dark ? 0.055 : 0.083).ignoresSafeArea() }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(metrics.heading)
            .foregroundStyle(.secondary)
            .padding(.leading, metrics.narrow ? 2 : 7)
            .padding(.vertical, 7)
    }

    private func item(_ screen: Workspace) -> some View {
        let transferring = screen == .monitor && model.showsTransfer
        let selected = !state.settingsSelected && state.screen == screen
        return SidebarLabel(metrics: metrics, title: screen.displayTitle(transferring: transferring),
                            symbol: transferring ? "arrow.down.circle.fill" : screen.symbol, selected: selected)
            .badge(screen == .queue ? model.library.queued.count : 0)
            .tag(screen)
    }
}

private struct SidebarFooter: View {
    @EnvironmentObject private var state: LibraryState
    let metrics: SidebarMetrics

    // Allow for the native list's vertical insets around the single pinned row.
    private var height: CGFloat { metrics.contentHeight + 30 }

    var body: some View {
        List(selection: Binding<PreferencePane?>(
            get: { state.settingsSelected ? .general : nil },
            set: { if $0 != nil { state.preferences(.general) } }
        )) {
            HStack {
                SidebarLabel(metrics: metrics, title: String(localized: "设置"),
                             symbol: "gearshape", selected: state.settingsSelected)
                Spacer(minLength: 4)
                Button {
                    state.sheet = .access
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: metrics.symbol))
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
        .scrollContentBackground(.hidden)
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
