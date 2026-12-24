import SwiftUI
import NanoIngestCore

struct SetupCard: View {
    @Environment(\.interfaceStyle) private var style
    @Environment(\.overviewLayout) private var metrics
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    let profile: IngestProfile
    let live: Bool

    var body: some View {
        VStack(spacing: 0) {
            if !live { controls }
            DevicePath(profile: profile, live: live)
            if !live { ruleSummary }
        }
        .overviewPanel(live: live)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Text("来源和目标").font(metrics.cardTitle)
                .lineLimit(1).minimumScaleFactor(0.85).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Toggle("自动导入", isOn: $model.configuration.importOnConnect)
                .toggleStyle(.switch)
                .font(style == .classic ? metrics.caption.weight(.medium) : nil)
                .disabled(!model.canToggleAutomaticImport)
        }
        .padding(.horizontal, metrics.cardInset).padding(.top, metrics.compact ? 15 : 17)
    }

    @ViewBuilder private var ruleSummary: some View {
        Divider()
        HStack(spacing: metrics.compact ? 12 : 14) {
            Image(systemName: profile.canDeleteOriginals ? "exclamationmark.triangle" : "checkmark.shield")
                .font(.system(size: metrics.compact ? 22 : 25, weight: .medium))
                .frame(width: metrics.compact ? 24 : 28)
                .foregroundStyle(profile.canDeleteOriginals ? Color.orange : .green)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.canDeleteOriginals
                     ? String(localized: "此规则会在直传校验通过后删除原件。") : String(localized: "原件保留在相机上"))
                    .font(.system(size: metrics.compact ? 15 : 17, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    Text(profile.transferMode.displayName + "  ·  " + profile.verificationDescription)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.transferMode.displayName)
                        Text(profile.verificationDescription)
                    }
                }
                .font(metrics.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("编辑规则", systemImage: "slider.horizontal.3") { state.editRule(profile.id) }
                .fixedSize()
        }
        .padding(.vertical, metrics.compact ? 12 : 15)
        .padding(.horizontal, metrics.compact ? 16 : 21)
        .background(Color(nsColor: .quaternaryLabelColor).opacity(0.23))
    }
}
