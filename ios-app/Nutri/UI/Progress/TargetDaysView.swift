import NutriKit
import SwiftUI

/// The head of "Progress": how many full days of the period met the calorie target, and the days of a week as rings. How it is counted is folded.
struct TargetDaysView: View {
    /// The calories of the period: the rings show them, the words come from its `target`.
    let calories: DayChart
    let period: ProgressPeriod
    let setTarget: () -> Void
    let open: (DiaryDate) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var days: TargetDays { calories.target }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            head
            if period == .week { rings }
            if days.goal == nil { Button("Set a target", action: setTarget).buttonStyle(.capsule(.field)) }
            explanation
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The number

    private var head: some View {
        HStack(alignment: .center, spacing: Space.s4) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { result }
            } else {
                HStack(alignment: .center, spacing: Space.s4) { result }
            }
            if period == .week, days.earnsMedal {
                Spacer(minLength: 0)
                SectionPicture(picture: .medal)
            }
        }
        .accessibilityElement(children: .combine)
    }
    @ViewBuilder
    private var result: some View {
        if days.full.isEmpty {
            Text("There are no full days yet. Today and days with unknown values are not counted.").font(Typo.rowTitle).foregroundStyle(Theme.ink)
        } else if days.onTarget.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(days.full.count) full days logged").font(Typo.section).foregroundStyle(Theme.ink)
                if let none = days.noneOnTarget {
                    Text(verbatim: none).font(Typo.micro).foregroundStyle(Theme.ink2)
                } else {
                    Text("With a calorie target you will see here how many days met it.").font(Typo.micro).foregroundStyle(Theme.ink2)
                }
            }
        } else {
            MarkedText(NumberText.app.marked(Double(days.onTarget.count)), .hero)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: days.ofFull).font(Typo.section).foregroundStyle(Theme.ink)
                if let meaning = days.meaning { Text(verbatim: meaning).font(Typo.micro).foregroundStyle(Theme.ink2) }
            }
            .multilineTextAlignment(.leading)
        }
    }

    // MARK: The week

    private var rings: some View {
        HStack(alignment: .top, spacing: Space.s1) {
            ForEach(calories.days) { ring($0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: calories.nutrient.title))
    }
    private func ring(_ day: DayValue) -> some View {
        let isToday = day.date == calories.today, isMet = days.onTarget.contains(day.date)
        return Button { open(day.date) } label: {
            VStack(spacing: 3) {
                DayRing(share: calories.share(day), isMet: isMet, isOver: calories.isOver(day))
                Text(verbatim: ProgressDate.weekdayShort(day.date))
                    .font(isToday ? Typo.micro.weight(.bold) : Typo.micro)
                    .foregroundStyle(isToday ? Theme.ink : Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken(day, isMet: isMet)))
        .accessibilityHint(Text("Opens the day"))
    }
    private func spoken(_ day: DayValue, isMet: Bool) -> String {
        let words = ProgressDate.weekday(day.date) + ", " + calories.spoken(day)
        return isMet ? words + ", " + String(localized: "on target") : words
    }

    // MARK: How it is counted

    private var explanation: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Space.s1) {
                if let others = days.others(isNamed: period.hasWideBars, isTodayLogged: calories.days.last?.isLogged == true) { Text(verbatim: others) }
                Text("A full day: every entry knows its calories, and there are at least \(NumberText.app(days.enough)) kcal.")
            }
            .font(Typo.micro)
            .foregroundStyle(Theme.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("How this is counted").font(Typo.rowSub).foregroundStyle(Theme.ink2).frame(minHeight: Space.tap)
        }
        .tint(Theme.ink2)
        .hairline()
    }
}

/// A day as a small dial: how much of the target, a tick when the day is on target. Red only for a day over it.
struct DayRing: View {
    /// nil: nothing is known of the day, the ring stays empty.
    let share: Double?
    let isMet: Bool
    var isOver = false
    private static let line: CGFloat = 5

    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.09), lineWidth: Self.line)
            if let share, share > 0 {
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, share)))
                    .stroke(isMet ? Theme.ok : isOver ? Theme.overFill : Theme.yolk, style: StrokeStyle(lineWidth: Self.line, lineCap: .round))
                    // From the top, clockwise.
                    .rotationEffect(.degrees(-90))
            }
            if isMet { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ok) }
        }
        .padding(Self.line / 2)
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 44)
        .accessibilityHidden(true)
    }
}

#Preview("Days on target") {
    let json = Data(#"""
    {"from":"2026-12-04","to":"2026-12-10","today":"2026-12-10","goals":{"kcal":2300},"days":[{"date":"2026-12-07","entries":3,"kcal":2250,"incomplete":[]},
     {"date":"2026-12-08","entries":3,"kcal":2640,"incomplete":[]},{"date":"2026-12-09","entries":3,"kcal":1950,"incomplete":["kcal"]},
     {"date":"2026-12-10","entries":1,"kcal":620,"incomplete":[]}]}
    """#.utf8)
    ScrollView {
        if let stats = try? JSONDecoder().decode(PeriodStats.self, from: json) {
            TargetDaysView(calories: DayChart(.kcal, stats, period: .week, today: DiaryDate("2026-12-10")!), period: .week, setTarget: {}, open: { _ in })
                .card()
                .padding(Space.s5)
        }
    }
    .background(Theme.bg)
}
