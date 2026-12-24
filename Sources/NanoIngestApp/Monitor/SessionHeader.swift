import SwiftUI
import Charts
import NanoIngestCore

struct SessionHeader: View {
    @Environment(\.compactOverview) private var short
    let sample: TransferProgress
    let rate: TransferRate
    let resuming: Bool
    let recording: Bool

    private var headline: String {
        recording ? String(localized: "正在更新导入账本") : sample.headline(resuming: resuming)
    }

    var body: some View {
        GeometryReader { box in
            let compact = box.size.width < 750
            let diameter: CGFloat = compact ? 104 : short ? 116 : 142
            HStack(spacing: compact ? 14 : 19) {
                FileGauge(progress: sample, size: diameter, stream: rate.stream)
                VStack(alignment: .leading, spacing: compact ? 9 : 12) {
                    Text(headline)
                        .font(.system(size: compact ? 21 : 27, weight: .bold))
                        .lineLimit(2).minimumScaleFactor(0.78)
                        .accessibilityAddTraits(.isHeader)
                    Text(sample.filename)
                        .font(.system(size: compact ? 14 : 16)).lineLimit(1)
                        .truncationMode(.middle).help(sample.filename)
                    let done = FileSize.text(sample.readBackBytes ?? sample.completedBytes)
                    Text("\(done) / \(FileSize.text(sample.totalBytes))")
                        .font(.system(size: compact ? 14 : 16))
                        .foregroundStyle(.secondary).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider()
                RatePlot(rate: rate, measuring: !recording)
                    .id(rate.reading)
                    .transition(.identity)
                    .frame(width: box.size.width * (compact ? 0.385 : 0.482))
            }
        }
        .frame(height: short ? 128 : 158)
        .padding(.leading, 10)
    }
}

private struct FileGauge: View {
    @Environment(\.interfaceMotion) private var motion
    let progress: TransferProgress
    let size: CGFloat
    let stream: UUID

    var body: some View {
        let checking = progress.readBackBytes != nil
        let tint: Color = checking ? .green : .accentColor
        ZStack {
            Circle().stroke(tint.opacity(0.19), lineWidth: size * 0.077)
                .animation(motion.feedback, value: checking)
            GaugeReading(value: progress.fraction, size: size, tint: tint)
                .animation(motion.progress, value: progress.fraction)
                .id(stream)
                .transition(.identity)
        }
        .frame(width: size, height: size)
        .padding(6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(checking ? String(localized: "校验进度") : String(localized: "当前文件进度"))
        .accessibilityValue(progress.displayedFraction.formatted(.percent))
    }
}

/// One interpolated value drives both the arc and its number. Withhold 100% until
/// the engine confirms the end of the phase. Accessibility reads the actual sample.
struct GaugeReading: View, Animatable {
    var value: Double
    let size: CGFloat
    let tint: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var displayedFraction: Double {
        TransferProgress.displayedFraction(value)
    }

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: value)
                .stroke(tint, style: StrokeStyle(lineWidth: size * 0.077, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(displayedFraction, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: size * 0.262, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.72)
                .lineLimit(1)
                .padding(10)
        }
    }
}

private struct RatePlot: View {
    @Environment(\.compactOverview) private var short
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
        VStack(alignment: .leading, spacing: 5) {
            Text(checking ? String(localized: "校验速度") : String(localized: "写入速度"))
                .font(.system(size: 14)).foregroundStyle(.secondary)
            let speed = measuring ? rate.current : nil
            Text(speed.map(Self.formatted) ?? "—")
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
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
            .frame(height: short ? 62 : 90)
            .animation(motion.progress, value: points.last?.uptime)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    static func formatted(_ bytes: Double) -> String {
        let value = bytes < 1_000_000 ? bytes / 1000 : bytes / 1_000_000
        let unit = bytes < 1_000_000 ? " KB/s" : " MB/s"
        return value.formatted(.number.precision(.fractionLength(1))) + unit
    }
}
