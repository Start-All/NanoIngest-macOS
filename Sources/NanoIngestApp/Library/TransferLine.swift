import SwiftUI
import NanoIngestCore

struct TransferLine: View {
    let progress: TransferProgress
    let resuming: Bool

    var body: some View {
        let stage = progress.headline(resuming: resuming)
        let amount = FileSize.text(progress.readBackBytes ?? progress.completedBytes)
        let total = FileSize.text(progress.totalBytes)
        HStack(spacing: 14) {
            Image(systemName: progress.readBackBytes == nil ? "arrow.down.doc.fill" : "checkmark.shield.fill")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .font(.system(size: 32))
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                HStack {
                    Text(stage).font(.headline)
                    Text(progress.filename).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(progress.fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
                ProgressView(value: progress.fraction)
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
