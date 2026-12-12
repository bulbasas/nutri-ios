import Foundation

/// How many full days of a period met the calorie target. The rule is the same on the site and on Android; change them together.
///
/// A full day is over, every entry of it knows its calories, and there are enough of them for a day that was logged: 40 % of the target, or
/// 800 kcal without one. It is on target within 10 % of the target, above or below. The dial of today uses the same border: up to 10 % over
/// the target it says "On target", red only beyond (`isOver`).
public struct TargetDays: Hashable, Sendable {
    /// Calories; nil: there is no target, and no day can meet it.
    public let goal: Double?
    /// The full days, the oldest first.
    public let full: [DiaryDate]
    /// Those of them that met the target.
    public let onTarget: [DiaryDate]
    /// Days before today without entries.
    public let empty: [DiaryDate]
    /// Days before today with entries that are not full.
    public let partly: [DiaryDate]
    /// Days before today the answer knows nothing final about: it was saved on the phone earlier.
    public let notLoaded: [DiaryDate]

    /// - Parameters:
    ///   - count: the days of the period, today included.
    ///   - today: of the diary, now. The answer may be older.
    ///   - goal: calories of today's target. It counts for the whole period, as in the charts.
    public init(_ stats: PeriodStats, days count: Int, today: DiaryDate, goal: Double?) {
        let goal = goal.flatMap { $0 > 0 ? $0 : nil }
        let known = Dictionary(stats.days.filter { $0.entries > 0 }.map { ($0.date, $0) }) { $1 }
        var full: [DiaryDate] = [], onTarget: [DiaryDate] = [], empty: [DiaryDate] = [], partly: [DiaryDate] = [], notLoaded: [DiaryDate] = []
        for ago in stride(from: count - 1, to: 0, by: -1) {
            let date = today.adding(days: -ago)
            // The day that was "today" when the answer came went on after it.
            guard date < stats.today else { notLoaded.append(date); continue }
            guard let day = known[date] else { empty.append(date); continue }
            guard let kcal = day.totals.kcal, !day.incomplete.contains(.kcal), Self.isEnough(kcal, goal: goal) else { partly.append(date); continue }
            full.append(date)
            if let goal, Self.isOnTarget(kcal, goal: goal) { onTarget.append(date) }
        }
        self.goal = goal
        self.full = full; self.onTarget = onTarget; self.empty = empty; self.partly = partly; self.notLoaded = notLoaded
    }

    /// What "on target" means, in calories.
    public var range: ClosedRange<Double>? { goal.map { $0 * 0.9...$0 * 1.1 } }

    /// The least calories of a full day.
    public var enough: Double { Self.enough(goal: goal) }
    /// The medal: every full day is on target, and there are three of them at least. One good day is not a week yet.
    public var earnsMedal: Bool { onTarget.count > 2 && onTarget.count == full.count }

    private static func enough(goal: Double?) -> Double { goal.map { 0.4 * $0 } ?? 800 }
    /// Enough calories for a day that was logged to its end.
    public static func isEnough(_ kcal: Double, goal: Double?) -> Bool { kcal >= enough(goal: goal) - hair }
    /// Within 10 % of the target, above or below: 2 070 to 2 530 for 2 300.
    public static func isOnTarget(_ kcal: Double, goal: Double) -> Bool { abs(kcal - goal) <= 0.1 * goal + hair }
    /// Over the target by more than 10 %: red in Progress, on the dial and on the day ruler. 2 400 of 2 300 is not, 2 600 is.
    public static func isOver(_ kcal: Double, goal: Double) -> Bool { kcal > goal && !isOnTarget(kcal, goal: goal) }
    /// 10 % of a round target is not exact in binary: a day right on the border counts.
    private static let hair = 1e-6
}
