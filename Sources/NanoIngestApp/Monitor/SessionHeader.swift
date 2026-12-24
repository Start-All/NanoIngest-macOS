import SwiftUI
import Charts
import NanoIngestCore

struct SessionHeader: View {
    @Environment(\.compactOverview) private var short
    @Environment(\.overviewColumns) private var columns
    @Environment(\.interfaceMotion) private var motion
    let sample: TransferProgress
    let rate: TransferRate
    let resuming: Bool
    let recorded: Bool

    private var headline: String {
        recorded ? String(localized: "已写入账本") : sample.headline(resuming: resuming)
    }

    var body: some View {
        let stacked = columns == .single
        GeometryReader { box in
            let compact = box.size.width < 805
            let diameter: CGFloat = stacked ? 90 : compact ? 104 : short ? 116 : 142
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                 : AnyLayout(HStackLayout(spacing: compact ? 13 : 17))
            layout {
                TransferReadout(sample: sample) { fraction, bytes in
                    HStack(spacing: compact ? 13 : 17) {
                        FileGauge(progress: sample, size: diameter, fraction: fraction)
                        VStack(alignment: .leading, spacing: compact ? 9 : 10) {
                            Text(headline)
                                .immediateTitle()
                                .font(.system(size: compact ? 24 : 31, weight: .bold))
                                .lineLimit(1).minimumScaleFactor(0.72).allowsTightening(true)
                                .frame(height: compact ? 30 : 38, alignment: .leading)
                                .help(headline)
                                .accessibilityAddTraits(.isHeader)
                            Text(sample.filename)
                                .font(.system(size: compact ? 15 : 18)).lineLimit(1)
                                .minimumScaleFactor(0.88).truncationMode(.middle).help(sample.filename)
                            let done = FileSize.text(bytes)
                            Text("\(done) / \(FileSize.text(sample.totalBytes))")
                                .font(.system(size: compact ? 15 : 18))
                                .foregroundStyle(.secondary).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .animation(motion.progress(to: sample.fraction), value: sample.fraction)
                .id(rate.stream)
                .transition(.identity)
                if !stacked { Divider() }
                RatePlot(rate: rate, measuring: !recorded)
                    .id(rate.stream)
                    .transition(.identity)
                    .frame(width: stacked ? box.size.width : box.size.width * (compact ? 0.385 : 0.478))
            }
        }
        .frame(height: stacked ? 176 : short ? 128 : 158)
        .padding(.leading, stacked ? 0 : 10)
    }
}

private struct FileGauge: View {
    let progress: TransferProgress
    let size: CGFloat
    let fraction: Double

    var body: some View {
        let checking = progress.readBackBytes != nil
        let tint: Color = checking ? .green : .accentColor
        ZStack {
            Circle().stroke(tint.opacity(0.19), lineWidth: size * 0.077)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: size * 0.077, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(TransferProgress.displayedFraction(fraction), format: .percent.precision(.fractionLength(0)))
                .font(.system(size: size * 0.25, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.72)
                .lineLimit(1)
                .padding(10)
        }
        .frame(width: size, height: size)
        .padding(6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(checking ? String(localized: "校验进度") : String(localized: "当前文件进度"))
        .accessibilityValue(progress.displayedFraction.formatted(.percent))
    }
}

private struct RatePlot: View {
    @Environment(\.compactOverview) private var short
    @Environment(\.overviewColumns) private var columns
    @Environment(\.interfaceMotion) private var motion
    let rate: TransferRate
    let measuring: Bool
    private var checking: Bool { rate.reading }

    var body: some View {
        let points = rate.series
        let tint = checking ? Color.green : Color.accentColor
        let end = points.last?.uptime ?? 0
        let start = max(end - TransferRate.horizon, min(end - 4, points.first?.uptime ?? end - 4))
        let maxRate = max(1, points.map(\.bytesPerSecond).max() ?? 1)
        let stacked = columns == .single
        let layout = stacked ? AnyLayout(HStackLayout(spacing: 12))
                             : AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
        layout {
            VStack(alignment: .leading, spacing: 5) {
                Text(checking ? String(localized: "校验速度") : String(localized: "写入速度"))
                    .font(.system(size: 15)).foregroundStyle(.secondary)
                let speed = measuring ? rate.current : nil
                Text(speed.map(Self.formatted) ?? "—")
                    .font(.system(size: stacked ? 23 : 28, weight: .bold))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(width: stacked ? 148 : nil, alignment: .leading)
            Chart(points) { point in
                AreaMark(x: .value("Time", point.uptime), yStart: .value("Base", 0.0),
                         yEnd: .value("Bytes", point.bytesPerSecond))
                    .foregroundStyle(.linearGradient(colors: [tint.opacity(0.28), tint.opacity(0.025)],
                                                     startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", point.uptime), y: .value("Bytes", point.bytesPerSecond))
                    .foregroundStyle(tint)
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .chartXScale(domain: start...end)
            .chartYScale(domain: 0...(maxRate * 1.12))
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(values: (0...4).map { Double($0) * maxRate * 0.28 }) { _ in
                    AxisGridLine(stroke: .init(lineWidth: 0.6))
                        .foregroundStyle(Color.secondary.opacity(0.24))
                }
            }
            .frame(height: short || stacked ? 62 : 90)
            .animation(motion.progress, value: points.last?.uptime)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    nonisolated static func formatted(_ bytes: Double) -> String {
        let value = bytes < 1_000_000 ? bytes / 1000 : bytes / 1_000_000
        let unit = bytes < 1_000_000 ? " KB/s" : " MB/s"
        return value.formatted(.number.precision(.fractionLength(1))) + unit
    }
}
