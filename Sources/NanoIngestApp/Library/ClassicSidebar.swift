import SwiftUI
import NanoIngestCore

/// The 0.2.0 appearance lives inside the same resizable split view as the
/// system sidebar. Both navigate through LibraryState and share the queue.
struct ClassicSidebar: View {
    @EnvironmentObject private var state: LibraryState
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.interfaceMotion) private var motion
    @State private var hover: Workspace?

    var body: some View {
        GeometryReader { geometry in
            // Give long labels more room near the 192 pt sidebar minimum.
            let inset = min(11, max(7, 7 + (geometry.size.width - 192) / 4))
            sidebar(inset: inset)
        }
    }

    private func sidebar(inset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    heading("工作区", inset: inset)
                    ForEach(Workspace.workItems, id: \.self) { row($0, inset: inset) }
                    heading("管理", inset: inset).padding(.top, 16)
                    ForEach(Workspace.managementItems, id: \.self) { row($0, inset: inset) }
                }
            }
            .scrollIndicators(.hidden)
            row(.preferences(.general), inset: inset)
                .padding(.bottom, 17)
        }
        .padding(.horizontal, 11)
        .padding(.top, 14)
        .background {
            if !reduceTransparency {
                Color.blue.opacity(scheme == .dark ? 0.055 : 0.083).ignoresSafeArea()
            }
        }
    }

    private func heading(_ title: LocalizedStringKey, inset: CGFloat) -> some View {
        Text(title).font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, inset).padding(.bottom, 4).padding(.top, 7)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ screen: Workspace, inset: CGFloat) -> some View {
        let settings = screen == .preferences(.general)
        let selected = settings ? state.settingsSelected : screen == state.screen
        let transferring = screen == .monitor && model.showsTransfer
        let title = settings ? String(localized: "设置") : screen.displayTitle(transferring: transferring)
        let symbol = transferring ? "arrow.down.circle.fill" : screen.symbol
        let count = screen == .queue ? model.library.queued.count : 0
        return HStack(spacing: 0) {
            Button {
                if settings { state.preferences(.general) }
                else if state.screen != screen { state.navigate(screen) }
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: symbol)
                        .font(.system(size: 20)).contentTransition(.identity)
                        .foregroundStyle(selected ? Color.accentColor : .primary.opacity(0.75))
                        .frame(width: 24).padding(.trailing, inset + 1)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.system(size: 17, weight: selected ? .medium : .regular))
                        .immediateTitle()
                        .lineLimit(1).allowsTightening(true).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    if count > 0 {
                        Text(count.formatted()).font(.system(size: 15)).fixedSize()
                            .countChange(count)
                            .foregroundStyle(.secondary)
                            .transition(motion.reduced ? .identity : .opacity)
                    }
                }
                .animation(motion.feedback, value: count == 0)
                .padding(.horizontal, inset)
                .frame(height: 39)
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if settings {
                Button { state.sheet = .access } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(Color.primary)
                        .frame(width: 39, height: 39)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("帮助与权限")
                .help("帮助与权限")
                .keyboardShortcut("/", modifiers: .command)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.17)
                      : Color.primary.opacity(hover == screen ? 0.065 : 0))
                .animation(motion.feedback, value: hover == screen)
                .animation(motion.selection, value: selected)
        }
        .onHover { if $0 { hover = screen } else if hover == screen { hover = nil } }
    }
}
