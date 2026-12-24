import SwiftUI
import NanoIngestCore

enum PreferencePane: Hashable {
    case general, storage, notifications, data
}

enum Workspace: Hashable {
    case monitor, queue, history, activity, rules, preferences(PreferencePane)

    static let workItems: [Self] = [.monitor, .queue, .history, .activity]
    static let managementItems: [Self] = [.rules, .preferences(.storage)]

    func displayTitle(transferring: Bool) -> String {
        self == .monitor && transferring ? String(localized: "自动导入") : title
    }

    var title: String {
        switch self {
        case .monitor: return String(localized: "概览")
        case .history: return String(localized: "导入账本")
        case .queue: return String(localized: "待传队列")
        case .activity: return String(localized: "运行日志")
        case .rules: return String(localized: "导入规则")
        case .preferences(.storage): return String(localized: "存储与网络")
        case .preferences: return String(localized: "偏好设置")
        }
    }

    var symbol: String {
        switch self {
        case .monitor: return "square.grid.2x2"
        case .history: return "clock.arrow.circlepath"
        case .queue: return "tray.full"
        case .activity: return "list.bullet.rectangle.portrait"
        case .rules: return "slider.horizontal.3"
        case .preferences(.storage): return "cylinder.split.1x2"
        case .preferences: return "gearshape"
        }
    }
}

enum ImportSheet: Hashable, Identifiable {
    case access, activity
    case camera(UUID)
    var id: Self { self }
}

/// The menu and keyboard commands operate on the same window selection.
@MainActor
final class LibraryState: ObservableObject {
    @Published var screen: Workspace = .monitor
    @Published var query = HistoryQuery(order: .newest)
    @Published var inspector = false
    @Published var sheet: ImportSheet?
    @Published var profileID: UUID?
    @Published var selected = Set<LedgerProjection.Item.ID>()

    // Sidebar shortcuts and the segmented picker share one selection.
    var preference: PreferencePane {
        get {
            if case .preferences(let pane) = screen { return pane }
            return .general
        }
        set { preferences(newValue) }
    }

    var settingsSelected: Bool {
        if case .preferences(let pane) = screen { return pane != .storage }
        return false
    }

    func navigate(_ screen: Workspace) {
        sheet = nil
        if screen != self.screen {
            inspector = false
            selected.removeAll()
            if screen == .queue || screen == .history {
                query = HistoryQuery(filter: screen == .queue ? .staged : .all, order: .newest)
            }
        }
        self.screen = screen
    }

    func editRule(_ profileID: UUID) {
        self.profileID = profileID
        navigate(.rules)
    }

    func inspect(_ file: ImportLedgerRecord) {
        show(.all)
        selected = [.file(file.id)]
        inspector = true
    }

    func preferences(_ pane: PreferencePane) {
        navigate(.preferences(pane))
    }

    func show(_ filter: HistoryFilter) {
        navigate(filter == .staged ? .queue : .history)
        query = HistoryQuery(filter: filter, order: .newest)
        selected.removeAll()
    }
}

struct PreferencesButton: View {
    @EnvironmentObject private var state: LibraryState
    var pane: PreferencePane = .general
    var title = String(localized: "设置…")
    var symbol = "gearshape"

    var body: some View {
        Button(title, systemImage: symbol) {
            state.preferences(pane)
        }
        .help(title)
    }
}

struct ErrorAlert: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @Environment(\.controlActiveState) private var controlState

    func body(content: Content) -> some View {
        content.alert("NanoIngest 需要注意", isPresented: Binding(
            get: { model.presentedError != nil && controlState != .inactive },
            set: { if !$0 { model.presentedError = nil } }
        )) {
            Button("好", role: .cancel) { model.presentedError = nil }
        } message: {
            Text(model.presentedError ?? "")
        }
    }
}
