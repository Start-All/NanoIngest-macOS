import SwiftUI
import NanoIngestCore

struct TransferLine: View {
    @Environment(\.interfaceStyle) private var style
    @Environment(\.interfaceMotion) private var motion
    let progress: TransferProgress
    let stream: UUID
    let recorded: Bool
    let resuming: Bool

    var body: some View {
        let stage = recorded ? String(localized: "已写入账本") : progress.headline(resuming: resuming)
        let checking = progress.readBackBytes != nil
        let total = FileSize.text(progress.totalBytes)
        HStack(spacing: 14) {
            Image(systemName: checking ? "checkmark.shield.fill" : "arrow.down.doc.fill")
                .contentTransition(.identity)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(checking ? Color.green : Color.accentColor)
                .font(style == .classic ? .system(size: 32) : .largeTitle)
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            TransferReadout(sample: progress) { fraction, bytes in
                VStack(spacing: 6) {
                    HStack {
                        Text(stage).font(.headline).immediateTitle().lineLimit(1).layoutPriority(1)
                        Text(progress.filename).foregroundStyle(.secondary).lineLimit(1)
                            .truncationMode(.middle).help(progress.filename)
                        Spacer(minLength: 0)
                        Text(TransferProgress.displayedFraction(fraction), format: .percent.precision(.fractionLength(0))).monospacedDigit()
                            .fixedSize()
                    }
                    ProgressView(value: fraction)
                        .tint(style == .classic ? (checking ? Color.green : .accentColor) : nil)
                        .accessibilityValue(progress.displayedFraction.formatted(.percent))
                        .accessibilityLabel(stage)
                    HStack {
                        Text(progress.profileName).lineLimit(1).help(progress.profileName)
                        Spacer(minLength: 0)
                        Text("\(FileSize.text(bytes)) / \(total)").monospacedDigit().fixedSize()
                    }
                    .font(.callout).foregroundStyle(.secondary)
                }
            }
            .animation(motion.progress(to: progress.fraction), value: progress.fraction)
            .id(stream)
            .transition(.identity)
        }
    }
}

/// Interpolate the bar, percentage and byte count as one measurement. Expose
/// the last engine sample to accessibility and preserve its exact byte count.
struct TransferReadout<Content: View>: View, Animatable {
    let sample: TransferProgress
    var animatableData: Double
    let content: (Double, Int64) -> Content

    init(sample: TransferProgress, @ViewBuilder content: @escaping (Double, Int64) -> Content) {
        self.sample = sample
        self.animatableData = sample.fraction
        self.content = content
    }

    var bytes: Int64 {
        let measured = sample.readBackBytes ?? sample.completedBytes
        guard animatableData < sample.fraction else { return measured }
        let interpolated = (max(0, animatableData) * Double(sample.totalBytes)).rounded()
        guard interpolated < Double(measured) else { return measured }
        return Int64(interpolated)
    }

    var body: some View {
        content(animatableData, bytes)
    }
}
