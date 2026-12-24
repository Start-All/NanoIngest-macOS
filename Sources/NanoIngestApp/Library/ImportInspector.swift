import SwiftUI
import NanoIngestCore

struct ReceiptStatus: View {
    @Environment(\.interfaceMotion) private var motion
    let file: ImportLedgerRecord

    private var indicator: (String, Color) {
        if file.retryRequestedAt != nil { return ("arrow.triangle.2.circlepath", .orange) }
        switch file.status {
        case .staged: return ("clock.fill", .orange)
        case .failed: return ("exclamationmark.triangle.fill", .red)
        case .skipped: return file.copyCheck == .identical ? ("equal.circle", .green) : ("forward.end", .secondary)
        case .imported: return file.copyCheck == .sha256 ? ("checkmark.circle.fill", .green) : ("arrow.down.circle", .secondary)
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: indicator.0)
                .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                .foregroundStyle(indicator.1)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(file.statusName)
                .allowsTightening(true)
                .contentTransition(motion.reduced ? .identity : .opacity)
        }
        .animation(motion.feedback, value: file.statusName)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .help(file.checkDescription)
    }
}

struct ImportInspector: View {
    @EnvironmentObject private var model: AppModel
    let file: ImportLedgerRecord?
    let count: Int

    var body: some View {
        if let file {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 9) {
                        Image(systemName: "film")
                            .font(.largeTitle).imageScale(.large)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(file.name)
                            .font(.title3.weight(.semibold))
                            .allowsTightening(true)
                            .multilineTextAlignment(.center)
                        ReceiptStatus(file: file)
                        Button("在访达中显示") { model.reveal(file) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)

                    Divider()
                    field(String(localized: "副本校验"), file.checkDescription)
                    field(String(localized: "文件大小"), FileSize.text(file.sourceByteCount))
                    if let date = file.mediaDate {
                        let zone = file.mediaTimeZoneIdentifier
                        field(String(localized: "拍摄时间"), captureDate(date, zone: zone), zone: zone)
                    }
                    field(String(localized: "更新时间"), file.updatedAt.formatted(date: .abbreviated, time: .standard))
                    Divider()
                    if let rule = model.configuration.profiles.first(where: { $0.id == file.profileID }) {
                        field(String(localized: "导入规则"), rule.displayName)
                    }
                    field(String(localized: "来源"), [file.sourceDeviceName, file.sourceRelativePath].filter { !$0.isEmpty }.joined(separator: " / "))
                    if !file.stagedRelativePath.isEmpty {
                        field(String(localized: "本地副本"), file.stagedRelativePath)
                        if file.status != .staged {
                            Button("显示保留的本地副本") { model.reveal(file, localCopy: true) }
                        }
                    }
                    field(String(localized: "目标路径"),
                          (file.destinationIdentity as NSString).appendingPathComponent(file.destinationRelativePath))
                    if !file.contentSHA256.isEmpty {
                        Divider()
                        field(String(localized: "源文件 SHA-256"), file.contentSHA256)
                    }
                }
                .font(.body)
                .padding(18)
                .textSelection(.enabled)
            }
        } else if count > 0 {
            ContentUnavailableView {
                Label("已选择 \(count) 个文件", systemImage: "doc.on.doc")
            } description: {
                Text("选择单个文件以查看完整路径和校验结果。")
            }
        } else {
            ContentUnavailableView("未选择文件", systemImage: "doc.text.magnifyingglass")
        }
    }

    private func field(_ title: String, _ value: String, zone: String = "") -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
            if zone.isEmpty {
                Text(value).fixedSize(horizontal: false, vertical: true)
            } else {
                ViewThatFits(in: .horizontal) {
                    Text(value + " · " + zone).fixedSize()
                    Text(value + "\n" + zone).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func captureDate(_ date: Date, zone: String) -> String {
        var format = Date.FormatStyle(date: .abbreviated, time: .standard)
        format.timeZone = TimeZone(identifier: zone) ?? .current
        return date.formatted(format)
    }
}
