import Accessibility
import Charts
import NutriKit
import SwiftUI

/// The weight: measurements as pale dots, the smoothed green line, the dashed line of the target. A finger on the chart reads one measurement.
struct WeightChart: View {
    let trend: WeightTrend
    @State private var touched: Date?
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 170

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            reading
            chart
                .frame(height: min(height, 260))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Weight chart"))
        .accessibilityValue(Text(verbatim: WeightChartDescriptor(trend: trend).summary))
        .accessibilityChartDescriptor(WeightChartDescriptor(trend: trend))
    }

    private var chart: some View {
        Chart {
            ForEach(trend.points) { point in
                AreaMark(x: .value("Day", moment(point.date)), yStart: .value("Weight", trend.range.lowerBound), yEnd: .value("Trend", point.trend))
                    .foregroundStyle(Theme.ok.opacity(0.1))
            }
            goalLine
            ForEach(trend.points) { point in marks(point) }
            reader
        }
        .chartYScale(domain: trend.range)
        .chartXSelection(value: $touched)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: Rule.hair)).foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let kg = value.as(Double.self) {
                        Text(verbatim: NumberText.app(kg, digits: 1)).numberStyle(.xs).foregroundStyle(Theme.ink2)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        // Near the right edge the chart offers less room than the day needs.
                        Text(verbatim: label(date)).font(Typo.micro).foregroundStyle(Theme.ink2).fixedSize()
                    }
                }
            }
        }
        .environment(\.timeZone, .gmt)
    }

    @ChartContentBuilder
    private var goalLine: some ChartContent {
        if let goal = trend.goalInRange {
            RuleMark(y: .value("Target", goal))
                .foregroundStyle(Theme.ink2)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
    }
    @ChartContentBuilder
    private func marks(_ point: WeightTrend.Point) -> some ChartContent {
        // Years of weighings are a cloud: the line is enough then.
        if trend.points.count < 400 {
            PointMark(x: .value("Day", moment(point.date)), y: .value("Weight", inside(point.kg)))
                .symbolSize(trend.points.count > 120 ? 8 : 18)
                .foregroundStyle(Theme.ink3.opacity(0.35))
        }
        LineMark(x: .value("Day", moment(point.date)), y: .value("Trend", point.trend))
            .foregroundStyle(Theme.ok)
            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }
    /// The line under the finger.
    @ChartContentBuilder
    private var reader: some ChartContent {
        if let chosen {
            RuleMark(x: .value("Day", moment(chosen.date)))
                .foregroundStyle(Theme.ink2)
                .lineStyle(StrokeStyle(lineWidth: Rule.hair))
            PointMark(x: .value("Day", moment(chosen.date)), y: .value("Trend", chosen.trend))
                .symbolSize(60)
                .foregroundStyle(Theme.ok)
        }
    }
    /// A measurement far off stays on the edge of the chart.
    private func inside(_ kg: Double) -> Double { min(max(kg, trend.range.lowerBound), trend.range.upperBound) }

    private var chosen: WeightTrend.Point? { touched.flatMap { trend.point(near: DiaryDate($0, in: .gmt)) } }
    /// The line keeps its place when nothing is touched, so the chart does not jump.
    private var reading: some View {
        Text(verbatim: chosen.map { point in
            let words = String(localized: "\(NumberText.app(point.kg, digits: 1)) kg, trend \(NumberText.app(point.trend, digits: 1))")
            return ProgressDate.day(point.date) + ": " + words
        } ?? " ")
        .font(Typo.caption)
        .foregroundStyle(Theme.ink)
        .monospacedDigit()
        .accessibilityHidden(true)
    }

    private func moment(_ date: DiaryDate) -> Date { date.start(in: .gmt) }
    /// Over more than a year the year says more than the day.
    private func label(_ moment: Date) -> String {
        let date = DiaryDate(moment, in: .gmt)
        let days = (trend.points.last?.date).flatMap { last in trend.points.first.map { last.days(since: $0.date) } } ?? 0
        return days > 400 ? ProgressDate.monthAndYear(date) : ProgressDate.dayShort(date)
    }
}

/// The chart for "Audio Graphs".
struct WeightChartDescriptor: AXChartDescriptorRepresentable {
    let trend: WeightTrend

    var summary: String {
        guard let first = trend.points.first, let last = trend.points.last else { return "" }
        func kg(_ value: Double) -> String { String(localized: "\(NumberText.app(value, digits: 1)) kilograms") }
        var parts = [String(localized: "Trend on \(ProgressDate.day(first.date)): \(kg(first.trend))"), String(localized: "on \(ProgressDate.day(last.date)): \(kg(last.trend))")]
        if let goal = trend.goal { parts.append(String(localized: "target \(kg(goal))")) }
        return parts.joined(separator: ", ")
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        let first = trend.points.first?.date ?? DiaryDate(dayNumber: 0)
        func at(_ date: DiaryDate) -> Double { Double(date.days(since: first)) }
        let end = max(1, trend.points.last.map { at($0.date) } ?? 1)
        let x = AXNumericDataAxisDescriptor(title: String(localized: "Day"), range: 0...end, gridlinePositions: []) { value in
            ProgressDate.withYear(first.adding(days: Int(value.rounded())))
        }
        let y = AXNumericDataAxisDescriptor(title: String(localized: "Weight"), range: trend.range, gridlinePositions: trend.goalInRange.map { [$0] } ?? []) { value in
            String(localized: "\(NumberText.app(value, digits: 1)) kilograms")
        }
        let line = trend.points.map { AXDataPoint(x: at($0.date), y: $0.trend) }, dots = trend.points.map { AXDataPoint(x: at($0.date), y: $0.kg) }
        return AXChartDescriptor(title: String(localized: "Weight chart"), summary: summary, xAxis: x, yAxis: y, additionalAxes: [],
                                 series: [AXDataSeriesDescriptor(name: String(localized: "Trend"), isContinuous: true, dataPoints: line),
                                          AXDataSeriesDescriptor(name: String(localized: "Weighings"), isContinuous: false, dataPoints: dots)])
    }
    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        let new = makeChartDescriptor()
        descriptor.title = new.title
        descriptor.summary = new.summary
        descriptor.xAxis = new.xAxis
        descriptor.yAxis = new.yAxis
        descriptor.series = new.series
    }
}
