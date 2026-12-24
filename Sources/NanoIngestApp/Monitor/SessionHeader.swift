import SwiftUI
import Charts
import NanoIngestCore

struct SessionHeader: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.compactOverview) private var short
    private var sample: TransferProgress? { model.progress }

    private var headline: String {
        if let sample { return sample.headline(resuming: model.statistics.resuming) }
        return model.statistics.resuming ? String(localized: "正在从这台 Mac 补传") : String(localized: "正在导入")
    }

    var body: some View {
        GeometryReader { box in
            let compact = box.size.width < 750
            let diameter: CGFloat = compact ? 104 : short ? 116 : 142
            HStack(spacing: compact ? 14 : 19) {
                if let sample {
                    FileGauge(progress: sample, checking: sample.readBackBytes != nil, size: diameter)
                } else {
                    ProgressView().controlSize(.large).frame(width: diameter + 12, height: diameter + 12)
                }
                VStack(alignment: .leading, spacing: compact ? 9 : 12) {
                    Text(headline)
                        .font(.system(size: compact ? 21 : 27, weight: .bold))
                        .lineLimit(2).minimumScaleFactor(0.78)
                        .accessibilityAddTraits(.isHeader)
                    if let sample {
                        Text(sample.filename)
                            .font(.system(size: compact ? 14 : 16)).lineLimit(1)
                            .truncationMode(.middle).help(sample.filename)
                        let done = FileSize.text(sample.readBackBytes ?? sample.completedBytes)
                        Text("\(done) / \(FileSize.text(sample.totalBytes))")
                            .font(.system(size: compact ? 14 : 16))
                            .foregroundStyle(.secondary).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.8)
                    } else {
                        Text("正在更新导入账本").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider()
                RatePlot(rate: model.statistics.rate)
                    .frame(width: box.size.width * (compact ? 0.385 : 0.482))
            }
        }
        .frame(height: short ? 128 : 158)
        .padding(.leading, 10)
    }
}

private struct FileGauge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: TransferProgress
    let checking: Bool
    var size: CGFloat = 126

    var body: some View {
        let value = progress.fraction
        let tint: Color = checking ? .green : .accentColor
        ZStack {
            Circle().stroke(tint.opacity(0.19), lineWidth: size * 0.077)
            Circle()
                .trim(from: 0, to: value)
                .stroke(tint, style: StrokeStyle(lineWidth: size * 0.077, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.18), value: value)
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: size * 0.262, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.72)
                .lineLimit(1)
                .padding(10)
        }
        .frame(width: size, height: size)
        .padding(6)
        .id([progress.filename, checking.description, progress.writingToQueue.description])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(checking ? String(localized: "校验进度") : String(localized: "当前文件进度"))
        .accessibilityValue(value.formatted(.percent))
    }
}

private struct RatePlot: View {
    @Environment(\.compactOverview) private var short
    let rate: TransferRate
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
            Text(rate.current.map(Self.formatted) ?? "—")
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
