import SwiftUI
import NanoIngestCore

struct SetupCard: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.compactOverview) private var compact
    @Environment(\.overviewColumns) private var columns
    let profile: IngestProfile
    let live: Bool

    var body: some View {
        let border = RoundedRectangle(cornerRadius: live ? 12 : 13, style: .continuous)
        VStack(spacing: 0) {
            if !live { controls }
            DevicePath(profile: profile, live: live)
            if !live { ruleSummary }
        }
        .background {
            Color(nsColor: .controlBackgroundColor).opacity(live ? 0 : 1)
            Color(nsColor: .quaternaryLabelColor).opacity(live ? 0.34 : 0)
        }
        .clipShape(border)
        .overlay(border.strokeBorder(Color(nsColor: .separatorColor).opacity(live ? 0 : 0.86), lineWidth: 0.8))
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Text("来源和目标").font(.system(size: compact ? 18 : 21, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.85).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Toggle("自动导入", isOn: $model.configuration.importOnConnect)
                .toggleStyle(.switch)
                .disabled(!model.canToggleAutomaticImport)
        }
        .padding(.horizontal, 20).padding(.top, 17)
    }

    @ViewBuilder private var ruleSummary: some View {
        Divider()
        HStack(spacing: columns == .single ? 9 : 14) {
            Image(systemName: profile.canDeleteOriginals ? "exclamationmark.triangle" : "checkmark.shield")
                .font(.system(size: compact ? 22 : 25, weight: .medium))
                .foregroundStyle(profile.canDeleteOriginals ? Color.orange : .green)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.canDeleteOriginals
                     ? String(localized: "此规则会在直传校验通过后删除原件。") : String(localized: "原件保留在相机上"))
                    .font(.system(size: compact ? 15 : 17, weight: .medium))
                Text(profile.transferMode.displayName + "  ·  " + profile.verificationDescription)
                    .font(.system(size: compact ? 13 : 15)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("编辑规则", systemImage: "slider.horizontal.3") { state.editRule(profile.id) }
                .controlSize(columns == .single ? .regular : .large)
                .fixedSize()
        }
        .padding(.vertical, 15)
        .padding(.horizontal, columns == .single ? 16 : 21)
        .background(Color(nsColor: .quaternaryLabelColor).opacity(0.23))
    }
}
