import Accessibility
import NutriKit
import SwiftUI

/// One nutrient by day in its color: bars, the dashed line of the target, the numbers.
///
/// A day without entries is a gap with "—", a day with unknown values has a paler striped top and "≥", today is paler because it is not over.
/// In the chart of a week every bar is a button that opens its day; in a longer one a tap chooses the nearest day.
struct DayBars: View {
    let chart: DayChart
    let period: ProgressPeriod
    let height: CGFloat
    @Binding var chosen: DiaryDate?
    let open: (DiaryDate) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var numberRoom: CGFloat = 15

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            head
            if !period.hasWideBars {
                narrow
            } else if typeSize.isAccessibilitySize {
                DayBarRows(chart: chart, open: open)
            } else {
                wide
            }
        }
    }

    private var head: some View {
        Group {
            if let goal = chart.goal {
                // In a list of rows there is no line.
                if period.hasWideBars, typeSize.isAccessibilitySize {
                    Text("target \(amount(goal))")
                } else {
                    Text("dashes: target \(amount(goal))")
                }
            } else {
                Text(verbatim: chart.nutrient.title + ", " + unit)
            }
        }
        .font(Typo.caption)
        .foregroundStyle(Theme.ink2)
    }
    private var unit: String { chart.nutrient == .kcal ? Wording.kcal : Wording.gram }
    private func amount(_ value: Double) -> String { NumberText.app(value) + "\u{A0}" + unit }

    // MARK: A week

    private var wide: some View {
        VStack(spacing: Space.s1) {
            GeometryReader { box in
                let layout = DayBarsLayout(chart, size: box.size, isWide: true, numberRoom: numberRoom)
                ZStack(alignment: .bottomLeading) {
                    DayBarsDrawing(layout: layout, color: chart.nutrient.color, chosen: nil)
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(layout.bars) { number($0) }
                    }
                }
            }
            .frame(height: height)
            HStack(spacing: 0) {
                ForEach(chart.days) { weekday($0) }
            }
        }
        // The whole column can be tapped, the name of the day too.
        .overlay {
            HStack(spacing: 0) {
                ForEach(chart.days) { column($0) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: chart.nutrient.title))
        .accessibilityChartDescriptor(DayChartDescriptor(chart: chart))
    }
    private func number(_ bar: DayBarsLayout.Bar) -> some View {
        Group {
            if bar.day.isLoaded {
                MarkedText(bar.day.number, .xs, color: chart.isOver(bar.day) ? Theme.over : Theme.ink)
            } else {
                // Not "—": nobody knows yet whether the day is empty.
                Image(systemName: "icloud.slash").font(Typo.micro).foregroundStyle(Theme.ink2)
            }
        }
            .padding(.bottom, bar.numberLift)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
    private func weekday(_ day: DayValue) -> some View {
        let isToday = day.date == chart.today
        return Text(verbatim: ProgressDate.weekdayShort(day.date))
            .font(isToday ? Typo.micro.weight(.bold) : Typo.micro)
            .foregroundStyle(isToday ? Theme.ink : Theme.ink2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
    private func column(_ day: DayValue) -> some View {
        Button { open(day.date) } label: {
            Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: ProgressDate.weekday(day.date) + ", " + chart.spoken(day)))
        .accessibilityHint(Text("Opens the day"))
    }

    // MARK: A month and longer

    private var narrow: some View {
        VStack(spacing: Space.s1) {
            GeometryReader { box in
                let layout = DayBarsLayout(chart, size: box.size, isWide: false, footRoom: 7)
                DayBarsDrawing(layout: layout, color: chart.nutrient.color, chosen: chosen)
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { place in
                        if let day = layout.day(at: place.x) { chosen = day == chosen ? nil : day }
                    }
            }
            .frame(height: height)
            dates
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: chart.nutrient.title + ", " + period.title))
        .accessibilityValue(Text(verbatim: spokenChoice))
        .accessibilityAdjustableAction { direction in
            if let day = chart.loggedDay(after: chosen, step: direction == .increment ? 1 : -1) { chosen = day }
        }
        .accessibilityAction(named: Text("Open the day")) { if let chosen { open(chosen) } }
        .accessibilityChartDescriptor(DayChartDescriptor(chart: chart))
    }
    private var spokenChoice: String {
        guard let chosen, let day = chart.days.first(where: { $0.date == chosen }) else { return chart.summary }
        return ProgressDate.full(day.date) + ": " + chart.spoken(day)
    }
    /// The first day, the middle and today.
    private var dates: some View {
        let first = ProgressDate.dayShort(chart.days.first?.date ?? chart.today), last = ProgressDate.dayShort(chart.today)
        let middle = ProgressDate.dayShort(chart.days[chart.days.count / 2].date)
        return ViewThatFits(in: .horizontal) {
            HStack { Text(verbatim: first); Spacer(); Text(verbatim: middle); Spacer(); Text(verbatim: last) }
            HStack { Text(verbatim: first); Spacer(); Text(verbatim: last) }
            VStack(alignment: .leading) { Text(verbatim: first + " – " + last) }
        }
        .font(Typo.micro)
        .foregroundStyle(Theme.ink2)
        .lineLimit(1)
    }
}

/// The week with the largest text sizes: a row for every day.
private struct DayBarRows: View {
    let chart: DayChart
    let open: (DiaryDate) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(chart.days) { day in
                Button { open(day.date) } label: { row(day) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: ProgressDate.weekday(day.date) + ", " + chart.spoken(day)))
                    .accessibilityHint(Text("Opens the day"))
            }
        }
    }
    private func row(_ day: DayValue) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    name(day)
                    Spacer(minLength: Space.s3)
                    number(day)
                }
                VStack(alignment: .leading, spacing: 0) {
                    name(day)
                    number(day)
                }
            }
            if day.isLogged, let goal = chart.goal {
                MiniBar(share: (day.value ?? 0) / goal, hasUnknown: !day.isFull, height: 8, color: chart.isOver(day) ? Theme.overFill : chart.nutrient.color)
            }
        }
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
        .contentShape(Rectangle())
        .hairline()
    }
    private func name(_ day: DayValue) -> some View {
        Text(verbatim: ProgressDate.weekday(day.date))
            .font(Typo.rowSub.weight(day.date == chart.today ? .bold : .regular))
            .foregroundStyle(Theme.ink)
    }
    @ViewBuilder
    private func number(_ day: DayValue) -> some View {
        if day.isLoaded {
            MarkedText(day.number, .s, color: chart.isOver(day) ? Theme.over : Theme.ink)
        } else {
            Text("not loaded").font(Typo.rowSub).foregroundStyle(Theme.ink2)
        }
    }
}

// MARK: - Drawing

private struct DayBarsDrawing: View {
    let layout: DayBarsLayout
    let color: Color
    let chosen: DiaryDate?
    @ScaledMetric(relativeTo: .caption) private var gridFont: CGFloat = 12

    var body: some View {
        let painter = DayBarsPainter(layout: layout, fill: color, chosen: chosen, gridFont: NumberStyle.xs.font(size: min(gridFont, 20)))
        Canvas { context, _ in painter.draw(context) }
            .accessibilityHidden(true)
    }
}

private struct DayBarsPainter {
    let layout: DayBarsLayout
    let fill: Color
    let chosen: DiaryDate?
    let gridFont: Font

    private var isNarrow: Bool { (layout.bars.first?.solid.width ?? 0) < 6 }
    /// Round at the top: a week, a month, three months.
    private var corner: CGFloat {
        let width = layout.bars.first?.solid.width ?? 0
        return width > 20 ? Radius.bar : min(4, width / 2)
    }

    func draw(_ context: GraphicsContext) {
        for line in layout.grid { draw(line, context) }
        context.fill(box(0, layout.ground, layout.size.width, Rule.hair), with: .color(Theme.line))
        for bar in layout.bars { draw(bar, context) }
        if let y = layout.goalY { drawGoal(y, context) }
        for line in layout.grid {
            let text = Text(verbatim: NumberText.app(line.value)).font(gridFont).foregroundStyle(Theme.ink2)
            let words = context.resolve(text), size = words.measure(in: layout.size)
            // On a patch of the card: the number stands over the bars.
            context.fill(box(0, line.y + 1, size.width + 4, size.height), with: .color(Theme.surface.opacity(0.85)))
            context.draw(words, at: CGPoint(x: 2, y: line.y + 1), anchor: .topLeading)
        }
    }

    private func draw(_ line: DayBarsLayout.GridLine, _ context: GraphicsContext) {
        context.fill(box(0, line.y, layout.size.width, Rule.hair), with: .color(Theme.line))
    }
    private func drawGoal(_ y: CGFloat, _ context: GraphicsContext) {
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y))
        line.addLine(to: CGPoint(x: layout.size.width, y: y))
        context.stroke(line, with: .color(Theme.ink2), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
    }

    private func draw(_ bar: DayBarsLayout.Bar, _ context: GraphicsContext) {
        if bar.day.date == chosen { drawChoice(bar, context) }
        if !bar.day.isLoaded { return }
        if !bar.day.isLogged { return drawGap(bar, context) }
        let whole = bar.hatch.map { bar.solid.union($0) } ?? bar.solid
        guard whole.height > 0 else { return }
        // Round at the top only: the round rectangle goes on under the ground, and what is under it is cut off.
        let round = min(corner, whole.height)
        var inside = context
        inside.clip(to: Path(whole))
        inside.clip(to: Path(roundedRect: CGRect(x: whole.minX, y: whole.minY, width: whole.width, height: whole.height + round * 2), cornerRadius: round))
        // Today is not over: paler.
        inside.fill(Path(bar.solid), with: .color(fill.opacity(bar.isToday ? 0.45 : 1)))
        if let over = bar.over { inside.fill(Path(over), with: .color(Theme.overFill)) }
        if let hatch = bar.hatch { draw(hatch: hatch, inside) }
    }
    /// "And something more": paler, with soft stripes.
    private func draw(hatch: CGRect, _ context: GraphicsContext) {
        var inside = context
        inside.clip(to: Path(hatch))
        inside.fill(Path(hatch), with: .color(fill.opacity(0.25)))
        var lines = Path()
        for x in DayRulerLayout.hatchStarts(from: hatch.minX, to: hatch.maxX, height: hatch.height, pitch: isNarrow ? 3 : 5) {
            lines.move(to: CGPoint(x: x, y: hatch.maxY))
            lines.addLine(to: CGPoint(x: x + hatch.height, y: hatch.minY))
        }
        inside.stroke(lines, with: .color(fill.opacity(0.6)), style: StrokeStyle(lineWidth: isNarrow ? 1 : 1.5))
    }
    /// Nothing was logged: a short line on the ground.
    private func drawGap(_ bar: DayBarsLayout.Bar, _ context: GraphicsContext) {
        context.fill(box(bar.solid.minX, layout.ground - Rule.hair, bar.solid.width, Rule.hair), with: .color(Theme.ink3))
    }
    /// A small mark under the chosen day.
    private func drawChoice(_ bar: DayBarsLayout.Bar, _ context: GraphicsContext) {
        var mark = Path()
        mark.move(to: CGPoint(x: bar.slot.midX, y: layout.ground + 1))
        mark.addLine(to: CGPoint(x: bar.slot.midX - 4, y: layout.ground + 7))
        mark.addLine(to: CGPoint(x: bar.slot.midX + 4, y: layout.ground + 7))
        mark.closeSubpath()
        context.fill(mark, with: .color(Theme.ink))
    }
    private func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path { Path(CGRect(x: x, y: y, width: max(0, width), height: max(0, height))) }
}

// MARK: - VoiceOver

/// The chart for "Audio Graphs": every day with its number, days without entries as gaps.
private struct DayChartDescriptor: AXChartDescriptorRepresentable {
    let chart: DayChart

    func makeChartDescriptor() -> AXChartDescriptor {
        let names = chart.days.map { ProgressDate.full($0.date) }
        let x = AXCategoricalDataAxisDescriptor(title: String(localized: "Day"), categoryOrder: names)
        let isCalories = chart.nutrient == .kcal
        let top = max(chart.highest, chart.goal ?? 0, 1)
        let y = AXNumericDataAxisDescriptor(title: chart.nutrient.title, range: 0...top, gridlinePositions: chart.goal.map { [$0] } ?? []) { value in
            isCalories ? Wording.spokenKcal(value) : Wording.spokenGrams(value.rounded())
        }
        let points = zip(chart.days, names).map { day, name in AXDataPoint(x: name, y: day.value, label: day.isFull ? nil : chart.spoken(day)) }
        return AXChartDescriptor(title: chart.nutrient.title, summary: chart.summary, xAxis: x, yAxis: y, additionalAxes: [],
                                 series: [AXDataSeriesDescriptor(name: chart.nutrient.title, isContinuous: false, dataPoints: points)])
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
