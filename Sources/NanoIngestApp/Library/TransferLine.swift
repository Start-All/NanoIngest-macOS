import SwiftUI
import NanoIngestCore

struct TransferLine: View {
    @Environment(\.interfaceMotion) private var motion
    let progress: TransferProgress
    let stream: UUID
    let recording: Bool
    let resuming: Bool

    var body: some View {
        let stage = recording ? String(localized: "正在更新导入账本") : progress.headline(resuming: resuming)
        let checking = progress.readBackBytes != nil
        let amount = FileSize.text(progress.readBackBytes ?? progress.completedBytes)
        let total = FileSize.text(progress.totalBytes)
        HStack(spacing: 14) {
            Image(systemName: checking ? "checkmark.shield.fill" : "arrow.down.doc.fill")
                .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                .animation(motion.feedback, value: checking)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(checking ? Color.green : Color.accentColor)
                .font(.system(size: 32))
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                HStack {
                    Text(stage).font(.headline)
                    Text(progress.filename).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(progress.displayedFraction, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
                ProgressView(value: progress.fraction)
                    .tint(checking ? .green : .accentColor)
                    .animation(motion.progress, value: progress.fraction)
                    .id(stream)
                    .transition(.identity)
                    .accessibilityValue(progress.displayedFraction.formatted(.percent))
                    .accessibilityLabel(stage)
                HStack {
                    Text(progress.profileName).lineLimit(1)
                    Spacer()
                    Text("\(amount) / \(total)").monospacedDigit()
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
