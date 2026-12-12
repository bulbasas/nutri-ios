import Accessibility
import Charts
import NutriKit
import SwiftUI

/// "Body" on "Progress": the last body fat, waist, chest and arm, each with its date, and the chart of body fat. Nothing when nothing is measured.
struct BodySection: View {
    /// To scroll to it.
    static let anchor = "body"
    let rows: [BodyRow]
    /// nil: not loaded, or no body fat.
    let bodyFat: BodySeries?

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: Space.s3) {
                SectionHeader(String(localized: "Body"))
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: row.title).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                                Text(verbatim: ProgressDate.withYear(row.date)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                            }
                            Spacer(minLength: Space.s2)
                            Text(verbatim: row.amount).numberStyle(.m).foregroundStyle(Theme.ink)
                        }
                        .padding(.vertical, Space.s2)
                        .frame(minHeight: Space.tap)
                        .hairline(row.id != rows.first?.id)
                        .accessibilityElement(children: .combine)
                    }
                }
                if let bodyFat, bodyFat.canDraw { BodyFatChart(series: bodyFat) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}

/// The workouts of the last 7 days: how many, how long, how much was burned; or that there were none. Not shown when the server does not say.
struct ActivitySection: View {
    let week: ProgressReport.WeekExercise?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let week {
            VStack(alignment: .leading, spacing: Space.s3) {
                SectionHeader(String(localized: "Activity"), picture: .activity) {
                    Text("7 days").font(Typo.caption).foregroundStyle(Theme.ink2)
                }
                if let numbers = ActivityText.numbers(week) {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: Space.s2) { cells(numbers) { EmptyView() } }
                    } else {
                        HStack(alignment: .top, spacing: Space.s3) { cells(numbers) { Theme.line.frame(width: Rule.hair) } }
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("No workouts in 7 days.").font(Typo.rowSub).foregroundStyle(Theme.ink2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
    @ViewBuilder
    private func cells<Line: View>(_ n: (sessions: String, minutes: String, kcal: String), @ViewBuilder _ line: () -> Line) -> some View {
        cell(String(localized: "Workouts"), n.sessions)
        line()
        cell(String(localized: "Time"), n.minutes)
        line()
        cell(String(localized: "Burned"), n.kcal)
    }
    private func cell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(Typo.caption).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: value).numberStyle(.m).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Body fat: the measurements as pale dots, the running median as the line. A finger on the chart reads one measurement. As `WeightChart`.
struct BodyFatChart: View {
    let series: BodySeries
    @State private var touched: Date?
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            reading
            chart.frame(height: min(height, 240))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Body fat chart"))
        .accessibilityValue(Text(verbatim: BodyFatChartDescriptor(series: series).summary))
        .accessibilityChartDescriptor(BodyFatChartDescriptor(series: series))
    }

    private var chart: some View {
        Chart {
            ForEach(series.points) { point in
                AreaMark(x: .value("Day", moment(point.date)), yStart: .value("Body fat", series.range.lowerBound), yEnd: .value("Trend", point.line))
                    .foregroundStyle(Theme.ok.opacity(0.1))
            }
            ForEach(series.points) { point in marks(point) }
            reader
        }
        .chartYScale(domain: series.range)
        .chartXSelection(value: $touched)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: Rule.hair)).foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(verbatim: NumberText.app(v, digits: 1)).numberStyle(.xs).foregroundStyle(Theme.ink2) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) { Text(verbatim: label(date)).font(Typo.micro).foregroundStyle(Theme.ink2).fixedSize() }
                }
            }
        }
        .environment(\.timeZone, .gmt)
    }

    @ChartContentBuilder
    private func marks(_ point: BodySeries.Point) -> some ChartContent {
        // Years of measurements are a cloud: the line is enough then.
        if series.points.count < 700 {
            PointMark(x: .value("Day", moment(point.date)), y: .value("Body fat", series.inside(point.value)))
                .symbolSize(series.points.count > 120 ? 8 : 18)
                .foregroundStyle(Theme.ink3.opacity(0.35))
        }
        LineMark(x: .value("Day", moment(point.date)), y: .value("Trend", point.line))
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
        }
    }

    private var chosen: BodySeries.Point? { touched.flatMap { series.point(near: DiaryDate($0, in: .gmt)) } }
    /// The line keeps its place when nothing is touched, so the chart does not jump.
    private var reading: some View {
        Text(verbatim: chosen.map { ProgressDate.withYear($0.date) + ": " + BodyRow.amount($0.value, .fat) } ?? " ")
            .font(Typo.caption)
            .foregroundStyle(Theme.ink)
            .monospacedDigit()
            .accessibilityHidden(true)
    }

    private func moment(_ date: DiaryDate) -> Date { date.start(in: .gmt) }
    /// Over more than 300 days the year says more than the day.
    private func label(_ moment: Date) -> String {
        let date = DiaryDate(moment, in: .gmt)
        let days = (series.points.last?.date).flatMap { last in series.points.first.map { last.days(since: $0.date) } } ?? 0
        return days > 300 ? ProgressDate.monthAndYear(date) : ProgressDate.dayShort(date)
    }
}

/// The chart for "Audio Graphs".
struct BodyFatChartDescriptor: AXChartDescriptorRepresentable {
    let series: BodySeries

    var summary: String {
        guard let first = series.points.first, let last = series.points.last else { return "" }
        return ProgressDate.withYear(first.date) + ": " + BodyRow.amount(first.value, .fat) + ", " + ProgressDate.withYear(last.date) + ": "
            + BodyRow.amount(last.value, .fat)
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        let first = series.points.first?.date ?? DiaryDate(dayNumber: 0)
        func at(_ date: DiaryDate) -> Double { Double(date.days(since: first)) }
        let end = max(1, series.points.last.map { at($0.date) } ?? 1)
        let x = AXNumericDataAxisDescriptor(title: String(localized: "Day"), range: 0...end, gridlinePositions: []) { value in
            ProgressDate.withYear(first.adding(days: Int(value.rounded())))
        }
        let y = AXNumericDataAxisDescriptor(title: String(localized: "Body fat"), range: series.range, gridlinePositions: []) { value in
            BodyRow.amount(value, .fat)
        }
        let line = series.points.map { AXDataPoint(x: at($0.date), y: $0.line) }, dots = series.points.map { AXDataPoint(x: at($0.date), y: $0.value) }
        return AXChartDescriptor(title: String(localized: "Body fat chart"), summary: summary, xAxis: x, yAxis: y, additionalAxes: [],
                                 series: [AXDataSeriesDescriptor(name: String(localized: "Trend"), isContinuous: true, dataPoints: line),
                                          AXDataSeriesDescriptor(name: String(localized: "Body fat"), isContinuous: false, dataPoints: dots)])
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

#Preview("Body") {
    let today = DiaryDate(Date(), in: .current)
    let fat = (0..<10).map { SeriesPoint(date: today.adding(days: -10 * $0), value: $0 == 4 ? 27.9 : 23.4 + Double($0) * 0.15) }
    ScrollView {
        BodySection(rows: [BodyRow(part: .fat, date: today, value: 23.4), BodyRow(part: .waist, date: today.adding(days: -9), value: 78)],
                    bodyFat: BodySeries(fat))
            .padding(Space.s5)
    }
    .background(Theme.bg)
}
