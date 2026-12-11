import Foundation
import NutriKit

// What the charts of "Progress" show, worked out from the answer of the server. No SwiftUI here: tested on Linux.

/// The period of the day charts.
enum ProgressPeriod: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case week = 7, month = 30, quarter = 90

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .week: String(localized: "7 days")
        case .month: String(localized: "30 days")
        case .quarter: String(localized: "90 days")
        }
    }
    /// A bar is wide enough for a number above it and a finger on it.
    var hasWideBars: Bool { self == .week }
}

/// One nutrient on one day.
struct DayValue: Identifiable, Hashable, Sendable {
    let date: DiaryDate
    /// The sum of the entries that know it. nil: nothing is logged or no entry knows it. Never 0 in place of "unknown".
    let value: Double?
    /// Some entries do not know it: the day has at least `value`.
    let isIncomplete: Bool
    let isLogged: Bool
    /// false: the chart was saved on the phone before this day came. What was eaten is not known here, which is not "nothing".
    var isLoaded = true

    var id: DiaryDate { date }
    /// Every entry knows it: such a day may be counted in an average.
    var isFull: Bool { isLogged && value != nil && !isIncomplete }
    var number: MarkedNumber { NumberText.app.marked(value, .sum(isIncomplete: isIncomplete)) }
}

/// One nutrient by day: every day of the period, also those without entries.
struct DayChart: Hashable, Sendable {
    let nutrient: Nutrient
    let days: [DayValue]
    let today: DiaryDate
    /// The target of today: it is drawn over the whole period.
    let goal: Double?
    /// The full days of the period, and those that met the calorie target. The same for every nutrient.
    let target: TargetDays

    /// - Parameter live: today as the phone knows it, with what the server does not have yet.
    init(_ nutrient: Nutrient, _ stats: PeriodStats, period: ProgressPeriod, today: DiaryDate, live: DiaryDay? = nil) {
        self.nutrient = nutrient
        self.today = today
        let goals = live?.goals ?? stats.goals
        goal = goals?[nutrient].flatMap { $0 > 0 ? $0 : nil }
        target = TargetDays(stats, days: period.rawValue, today: today, goal: goals?.kcal)
        let known = Dictionary(stats.days.map { ($0.date, $0) }) { $1 }
        days = (0..<period.rawValue).reversed().map { ago in
            let date = today.adding(days: -ago)
            if let live, live.date == date {
                return DayValue(date: date, value: live.entries.isEmpty ? nil : live.totals[nutrient], isIncomplete: live.isIncomplete(nutrient),
                                isLogged: !live.entries.isEmpty)
            }
            guard let day = known[date], day.entries > 0 else {
                return DayValue(date: date, value: nil, isIncomplete: false, isLogged: false, isLoaded: date <= stats.to)
            }
            return DayValue(date: date, value: day.totals[nutrient], isIncomplete: day.incomplete.contains(nutrient), isLogged: true)
        }
    }

    var hasEntries: Bool { days.contains { $0.isLogged } }
    var hasUnknown: Bool { days.contains { $0.isLogged && !$0.isFull } }
    var hasUnloaded: Bool { days.contains { !$0.isLoaded } }
    var highest: Double { days.compactMap(\.value).max() ?? 0 }

    /// The days an average counts: the full days, as far as every entry of them knows the nutrient.
    var counted: [DayValue] { days.filter { $0.isFull && target.full.contains($0.date) } }
    /// nil when there is nothing to count.
    var average: Double? {
        let values = counted.compactMap(\.value)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// 0...1 and more of the target; without one a logged day is a whole. nil: nothing is known of the day.
    func share(_ day: DayValue) -> Double? { day.value.map { value in goal.map { value / $0 } ?? 1 } }

    /// Only calories have an "over". A day on target is never red.
    func isOver(_ day: DayValue) -> Bool {
        guard nutrient == .kcal, let goal, let value = day.value else { return false }
        return TargetDays.isOver(value, goal: goal)
    }

    /// The day a step away that has entries; for stepping through a chart with VoiceOver.
    func loggedDay(after date: DiaryDate?, step: Int) -> DiaryDate? {
        let logged = days.filter(\.isLogged).map(\.date)
        guard let date else { return logged.last }
        return step > 0 ? logged.first { $0 > date } : logged.last { $0 < date }
    }

    // MARK: Read aloud

    /// "at least 1950 kilocalories, target 2300", "nothing logged".
    func spoken(_ day: DayValue) -> String {
        guard day.isLogged else { return day.isLoaded ? String(localized: "nothing logged") : String(localized: "not loaded") }
        let amount = Wording.spoken(day.number, nutrient == .kcal ? Wording.spokenKcal : Wording.spokenGrams)
        guard let goal else { return amount }
        return String(localized: "\(amount), target \(NumberText.app(goal))")
    }
    /// The whole chart in one sentence.
    var summary: String {
        guard let average else { return String(localized: "There are no full days to count an average from.") }
        let words = nutrient == .kcal ? Wording.spokenKcal(average) : Wording.spokenGrams(average.rounded())
        return String(localized: "Average per day: \(words)")
    }
}

/// Dates of the diary in words. The diary has days, not moments, so the time zone must not move them.
enum ProgressDate {
    private static var style: Date.FormatStyle { Date.FormatStyle(locale: AppLanguage.app.locale, timeZone: .gmt) }
    private static func moment(_ date: DiaryDate) -> Date { date.start(in: .gmt) }

    /// "Thu"
    static func weekdayShort(_ date: DiaryDate) -> String { moment(date).formatted(style.weekday(.abbreviated)) }
    /// "Thursday"
    static func weekday(_ date: DiaryDate) -> String { moment(date).formatted(style.weekday(.wide)) }
    /// "10 December"
    static func day(_ date: DiaryDate) -> String { moment(date).formatted(style.day().month(.wide)) }
    /// "10 Dec"
    static func dayShort(_ date: DiaryDate) -> String { moment(date).formatted(style.day().month(.abbreviated)) }
    /// "Thursday, 10 December"
    static func full(_ date: DiaryDate) -> String { moment(date).formatted(style.weekday(.wide).day().month(.wide)) }
    /// "10 December 2026"
    static func withYear(_ date: DiaryDate) -> String { moment(date).formatted(style.day().month(.wide).year()) }
    /// "Dec 2026"
    static func monthAndYear(_ date: DiaryDate) -> String { moment(date).formatted(style.month(.abbreviated).year()) }
}
