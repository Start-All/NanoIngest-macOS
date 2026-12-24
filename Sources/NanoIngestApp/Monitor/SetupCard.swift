import SwiftUI
import NanoIngestCore

struct SetupCard: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    @Environment(\.compactOverview) private var compact
    let profile: IngestProfile

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("来源和目标").font(.system(size: 18, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Toggle("自动导入", isOn: $model.configuration.importOnConnect)
                    .toggleStyle(.switch)
                    .disabled(model.blockingIssue != nil)
            }
            .padding(.horizontal, 20).padding(.top, 17)
            HStack(spacing: 14) {
                if profile.source.authorizationFolder.isConfigured {
                    CameraEndpoint(profile: profile)
                } else {
                    choice("camera", title: String(localized: "选择相机文件夹"), detail: String(localized: "选择相机上的 DCIM")) {
                        model.pairSource(for: profile.id)
                    }
                }
                Divider().frame(height: 78)
                if profile.destination.isConfigured {
                    DestinationEndpoint(profile: profile)
                } else {
                    choice("folder", title: String(localized: "选择目标文件夹"), detail: String(localized: "NAS、外置硬盘或此 Mac")) {
                        model.chooseDestination(for: profile.id)
                    }
                }
            }
            .frame(minHeight: compact ? 103 : 146)
            .padding(.horizontal, 18)
            Divider()
            HStack(spacing: 14) {
                Image(systemName: profile.deleteSourceAfterVerifiedImport ? "exclamationmark.triangle" : "checkmark.shield")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(profile.deleteSourceAfterVerifiedImport ? Color.orange : .green)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.deleteSourceAfterVerifiedImport
                         ? String(localized: "此规则会在直传校验通过后删除原件。") : String(localized: "原件保留在相机上"))
                        .font(.system(size: 15, weight: .medium))
                    Text(profile.transferMode.displayName + "  ·  " + profile.verification.displayName)
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("编辑规则", systemImage: "slider.horizontal.3") { state.editRule(profile.id) }
                    .controlSize(.large)
            }
            .padding(.vertical, 15)
            .padding(.horizontal, 21)
            .background(Color(nsColor: .quaternaryLabelColor).opacity(0.23))
        }
        .overviewPanel()
    }

    private func choice(_ icon: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 35, weight: .medium)).foregroundStyle(.blue)
                .frame(height: 42).accessibilityHidden(true)
            Button(action: action) { Text(title) }.controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(!model.canChangeFolders)
            Text(detail).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 8 : 16)
    }
}
