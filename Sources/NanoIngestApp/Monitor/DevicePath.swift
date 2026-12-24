import SwiftUI
import NanoIngestCore

/// Resolve the actual two endpoints. Queuing and resuming can happen during the
/// same visit, and a queued file no longer needs a camera to be connected.
struct DevicePath: View {
    @Environment(\.interfaceStyle) private var style
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    let profile: IngestProfile
    @Environment(\.overviewLayout) private var metrics
    let live: Bool
    private var fromMac: Bool { live && model.activity == .resuming }
    private var toMac: Bool { live && model.currentRoute?.writingToQueue == true }
    private var stacked: Bool { metrics.columns == .single }

    var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: live ? 6 : 11))
                             : AnyLayout(HStackLayout(spacing: metrics.compact ? 10 : live ? 16 : 14))
        layout {
            if fromMac {
                local
            } else if profile.source.authorizationFolder.isConfigured || live {
                CameraEndpoint(profile: profile, leading: live)
            } else {
                choice("camera", title: String(localized: "选择相机文件夹"), detail: String(localized: "选择相机上的 DCIM")) {
                    model.pairSource(for: profile.id)
                }
            }
            if live {
                let direction = stacked ? AnyLayout(HStackLayout(spacing: 9)) : AnyLayout(VStackLayout(spacing: 3))
                direction {
                    Image(systemName: stacked ? "arrow.down" : "arrow.right")
                        .font(.system(size: stacked ? 14 : metrics.compact ? 20 : 23, weight: .semibold))
                        .frame(width: stacked ? 40 : nil)
                        .accessibilityHidden(true)
                    Text(fromMac ? String(localized: "补传") : toMac ? String(localized: "暂存") : String(localized: "直传"))
                        .font(metrics.detail)
                }
                .foregroundStyle(.secondary)
                .frame(minWidth: 48)
                .fixedSize()
                .accessibilityElement(children: .combine)
            } else if stacked {
                Divider()
            } else {
                Divider().frame(height: metrics.compact ? 60 : 78).frame(width: 48)
            }
            if toMac {
                local
            } else if profile.destination.isConfigured || live {
                DestinationEndpoint(profile: profile)
            } else {
                choice("folder", title: String(localized: "选择目标文件夹"), detail: String(localized: "NAS、外置硬盘或此 Mac")) {
                    model.chooseDestination(for: profile.id)
                }
            }
        }
        .frame(minHeight: live || stacked ? nil : metrics.compact ? 118 : 146)
        .padding(.horizontal, metrics.compact ? 16 : live ? 29 : 18)
        .padding(.vertical, stacked ? 14 : live ? (metrics.compact ? 15 : 18) : 0)
    }

    private var local: some View {
        Endpoint(icon: "laptopcomputer", name: String(localized: "此 Mac"),
                 hint: (model.configuration.stagingFolder.displayPath as NSString).lastPathComponent,
                 status: .granted, help: String(localized: "查看待传文件")) {
            state.navigate(.queue)
        }
    }

    private func choice(_ icon: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        let layout = stacked ? AnyLayout(HStackLayout(spacing: 9)) : AnyLayout(VStackLayout(spacing: 9))
        return layout {
            Image(systemName: icon)
                .font(.system(size: stacked ? 26 : metrics.compact ? 32 : 35, weight: .medium)).foregroundStyle(Color.accentColor)
                .frame(width: stacked ? 40 : nil, height: 42).accessibilityHidden(true)
            VStack(alignment: stacked ? .leading : .center, spacing: stacked ? 4 : 9) {
                Button(title, action: action)
                    .primaryImportAction(style, large: true)
                    .disabled(!model.canChangeFolders)
                Text(detail).font(metrics.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: stacked ? .leading : .center)
        .padding(.vertical, stacked ? 0 : 12)
    }
}

struct CameraEndpoint: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    let profile: IngestProfile
    let leading: Bool

    var body: some View {
        let camera = model.attached(to: profile)
        let name = camera?.volumeName ?? (profile.source.volumeName.isEmpty ? profile.displayName : profile.source.volumeName)
        let first = (profile.source.authorizationFolder.displayPath as NSString).lastPathComponent
        let folder = profile.source.relativeFolders.first ?? ""
        let path = [first, folder == "." ? "" : folder].filter { !$0.isEmpty }.joined(separator: " / ")
        let permission = model.ruleAccess[profile.id]?.source.state ?? .checking
        Endpoint(icon: "camera", name: name, hint: path, camera: true, leading: leading, disabled: !profile.enabled,
                 status: camera == nil ? .unavailable : permission,
                 help: String(localized: "查看设备")) { state.sheet = .camera(profile.id) }
    }
}

struct DestinationEndpoint: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: LibraryState
    let profile: IngestProfile

    var body: some View {
        let info = location
        let permission = model.ruleAccess[profile.id]?.destination.state ?? .checking
        Endpoint(icon: info.icon, name: info.name, hint: info.path, disabled: !profile.enabled, status: permission,
                 help: profile.destination.displayPath) {
            if permission == .granted { model.reveal(profile.destination) }
            else { state.editRule(profile.id) }
        }
    }

    private var location: (icon: String, name: String, path: String) {
        let parts = profile.destination.displayPath.split(separator: "/")
        var name = String(localized: "此 Mac")
        var icon = "laptopcomputer"
        if parts.first == "Volumes", parts.count >= 2 {
            name = String(parts[1])
            let volume = model.mountedVolumes.first { $0.mountURL.lastPathComponent == name }
            icon = volume?.isNetwork == true ? "server.rack" : "externaldrive"
        }
        let folder = parts.first == "Volumes" && parts.count == 2 ? "" : parts.last.map(String.init) ?? ""
        let path = ([folder] + (model.currentRoute?.destinationSubfolder ?? "").split(separator: "/").map(String.init))
            .filter { !$0.isEmpty }.joined(separator: " / ")
        return (icon, name, path)
    }
}

private struct Endpoint: View {
    @Environment(\.overviewLayout) private var metrics
    @Environment(\.interfaceMotion) private var motion
    let icon: String
    let name: String
    let hint: String
    var camera = false
    var leading = false
    var disabled = false
    let status: PermissionState
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: metrics.compact ? 10 : 17) {
                Image(systemName: icon)
                    .font(.system(size: metrics.compact ? (camera ? 26 : 30) : (camera ? 32 : 38), weight: .medium))
                    .frame(width: metrics.compact ? 40 : 46).foregroundStyle(Color.accentColor).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: metrics.compact ? 4 : 5) {
                    HStack(spacing: metrics.compact ? 6 : 8) {
                        Text(name).font(.system(size: metrics.compact ? 16 : 19, weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle)
                            .help(name)
                        if metrics.columns == .single { Spacer(minLength: 0) }
                        Circle().fill(availability.1).frame(width: 9, height: 9)
                            .animation(motion.feedback, value: status)
                        Text(availability.0).font(.system(size: metrics.compact ? 13 : 16)).foregroundStyle(.secondary).fixedSize()
                    }
                    Text(hint).font(.system(size: metrics.compact ? 14 : 17)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).help(hint)
                }
            }
            // Anchor the icon and both text baselines independently of the
            // localized status width, including the intermediate permission check.
            .frame(maxWidth: metrics.columns == .single ? .infinity : metrics.compact ? 268 : 294, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: leading ? .leading : .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help)
        .accessibilityElement(children: .combine)
    }

    private var availability: (String, Color) {
        if disabled { return (String(localized: "已停用"), .secondary) }
        switch status {
        case .granted: return (camera ? String(localized: "已连接") : String(localized: "在线"), .green)
        case .checking: return (String(localized: "检查中"), .secondary)
        case .actionRequired: return (String(localized: "需授权"), .orange)
        case .notConfigured: return (String(localized: "未设置"), .secondary)
        case .unavailable: return (camera ? String(localized: "未连接") : String(localized: "离线"), .secondary)
        }
    }
}
