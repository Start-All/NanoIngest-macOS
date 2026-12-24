import SwiftUI
import NanoIngestCore

struct SetupCard: View {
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
        .overviewPanel()
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Text("来源和目标").font(.title2.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.85).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Toggle("自动导入", isOn: $model.configuration.importOnConnect)
                .toggleStyle(.switch)
                .disabled(!model.canToggleAutomaticImport)
        }
        .padding(.horizontal, 16).padding(.top, 15)
    }

    @ViewBuilder private var ruleSummary: some View {
        Divider()
        HStack(spacing: 12) {
            Image(systemName: profile.canDeleteOriginals ? "exclamationmark.triangle" : "checkmark.shield")
                .font(.title2.weight(.semibold)).frame(width: 24)
                .foregroundStyle(profile.canDeleteOriginals ? Color.orange : .green)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.canDeleteOriginals
                     ? String(localized: "此规则会在直传校验通过后删除原件。") : String(localized: "原件保留在相机上"))
                    .font(.workspaceBody.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    Text(profile.transferMode.displayName + "  ·  " + profile.verificationDescription)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.transferMode.displayName)
                        Text(profile.verificationDescription)
                    }
                }
                .font(.body).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("编辑规则", systemImage: "slider.horizontal.3") { state.editRule(profile.id) }
                .fixedSize()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
}
