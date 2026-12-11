import Foundation
import NutriKit

// Weights for the chart of "Progress". No SwiftUI here: tested on Linux.

enum WeightPeriod: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case month = 30, quarter = 90, year = 365, all = 0

    var id: Int { rawValue }
    /// Short: four of them stand in one row.
    var title: String {
        switch self {
        case .month: String(localized: "1 month")
        case .quarter: String(localized: "3 months")
        case .year: String(localized: "Year")
        case .all: String(localized: "All")
        }
    }
    var series: MetricSeries.Period { self == .all ? .all : .days(rawValue) }
}

/// The measurements of a period with their smoothed line, and what is still waiting on the phone.
struct WeightTrend: Hashable, Sendable {
    struct Point: Identifiable, Hashable, Sendable {
        let date: DiaryDate
        let kg: Double
        let trend: Double
        /// The server does not have it yet.
        var isWaiting = false
        var id: DiaryDate { date }
    }
    let points: [Point]
    let goal: Double?

    /// The line is the one of the server: each day moves it by a tenth towards the measurement. After a change that the server has not
    /// seen yet the phone goes on by the same rule.
    init(_ series: [SeriesPoint], pending: [DiaryDate: FieldChange<Double>] = [:], goal: Double?, period: WeightPeriod = .all, today: DiaryDate) {
        self.goal = goal
        let first = period == .all ? nil : today.adding(days: 1 - period.rawValue)
        let changes = pending.filter { !$0.value.isKept && $0.key <= today && (first == nil || $0.key >= first!) }
        var values = Dictionary(series.map { ($0.date, $0.value) }) { $1 }
        for (date, change) in changes {
            if case .set(let kg) = change { values[date] = kg } else { values[date] = nil }
        }
        let lines = Dictionary(series.map { ($0.date, $0.trend) }) { $1 }
        let firstChange = changes.keys.min()
        var last: (date: DiaryDate, trend: Double)?
        points = values.sorted { $0.key < $1.key }.map { date, kg in
            let isFromServer = firstChange.map { date < $0 } ?? true
            let known: Double? = isFromServer ? lines[date] ?? nil : nil
            let trend = known ?? last.map { $0.trend + (1 - pow(0.9, Double(max(1, date.days(since: $0.date))))) * (kg - $0.trend) } ?? kg
            last = (date, trend)
            return Point(date: date, kg: kg, trend: trend, isWaiting: changes[date] != nil)
        }
    }

    var latest: Point? { points.last }

    /// How the line has moved in a week, measured over at least 13 days, as on the server. nil: the period is too short to say.
    var weeklyChange: Double? {
        guard let last = points.last, let from = points.last(where: { last.date.days(since: $0.date) >= 13 }) else { return nil }
        return (last.trend - from.trend) / Double(last.date.days(since: from.date)) * 7
    }

    /// The weights the chart shows, with air above and below. The two most extreme of a hundred measurements do not stretch it, and a target
    /// far away does not press the line flat: then the target is only written in the head of the section.
    var range: ClosedRange<Double> {
        let sorted = points.map(\.kg).sorted(), cut = sorted.count >= 30 ? sorted.count / 50 : 0
        let values = sorted.dropFirst(cut).dropLast(cut) + points.map(\.trend)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let shownGoal = showsGoal(low, high) ? goal : nil
        return (min(low, shownGoal ?? low) - 0.5).rounded(.down)...(max(high, shownGoal ?? high) + 0.5).rounded(.up)
    }
    var goalInRange: Double? { goal.flatMap { range.contains($0) ? $0 : nil } }
    private func showsGoal(_ low: Double, _ high: Double) -> Bool {
        guard let goal else { return false }
        return goal > low - max(4, (high - low) * 1.5) && goal < high + max(4, (high - low) * 1.5)
    }

    /// The measurement nearest to a day, for reading the chart with a finger.
    func point(near date: DiaryDate) -> Point? { points.min { abs($0.date.days(since: date)) < abs($1.date.days(since: date)) } }

    /// "+0.3", "-0.3", "0": at most one decimal.
    static func signed(_ change: Double) -> String {
        let text = NumberText.app(change, digits: 1)
        return change > 0 && text != "0" ? "+" + text : text
    }
}

/// What a person types into the form.
enum WeightInput {
    /// The server takes 25 to 350 kg.
    static let allowed: ClosedRange<Double> = 25...350

    enum Answer: Hashable, Sendable {
        case empty
        case wrong
        case good(Double)
    }
    static func read(_ text: String) -> Answer {
        if text.trimmingCharacters(in: .whitespaces).isEmpty { return .empty }
        guard let kg = NumberText.parse(text), allowed.contains(kg) else { return .wrong }
        return .good((kg * 100).rounded() / 100)
    }
    /// Far from the last one: usually a slip of the finger. The person is asked to look again, nothing is refused.
    static func isFar(_ kg: Double, from last: Double?) -> Bool { last.map { abs(kg - $0) > $0 * 0.08 } ?? false }
}
