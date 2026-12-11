import Foundation

/// The day as a measuring scale in kcal: one part per meal, and the stretches written by an AI. The screen, the widgets and the lock screen
/// draw the same thing from it.
public struct DayScale: Codable, Hashable, Sendable {
    public struct Part: Codable, Hashable, Sendable, Identifiable {
        public var meal: Meal
        /// 0: nothing logged. nil: there are entries, and none knows its calories.
        public var kcal: Double?
        /// Some entries of the meal do not know their calories: the real part is longer.
        public var isIncomplete: Bool
        public var id: Meal { meal }
        public init(meal: Meal, kcal: Double?, isIncomplete: Bool) { self.meal = meal; self.kcal = kcal; self.isIncomplete = isIncomplete }
    }
    /// A stretch of the scale, in kcal from its beginning.
    public struct Span: Codable, Hashable, Sendable {
        public var from: Double
        public var to: Double
        public init(from: Double, to: Double) { self.from = from; self.to = to }
    }

    /// Always four: breakfast, lunch, dinner, snack.
    public var parts: [Part]
    /// What AI connections have logged (`DiaryEntry.loggedBy`), neighbours joined. Empty: nothing with known calories.
    public var aiSpans: [Span]
    /// The calories of the AI's entries. nil: an AI has logged something, but the calories are unknown; 0: it has logged nothing.
    public var aiKcal: Double?

    public init(_ entries: [DiaryEntry]) {
        parts = []
        aiSpans = []
        var at = 0.0
        for meal in Meal.allCases {
            let mine = entries.filter { $0.meal == meal }
            let sum = NutritionMath.sum(mine.map(\.nutrients))
            parts.append(Part(meal: meal, kcal: sum.totals.kcal, isIncomplete: sum.incomplete.contains(.kcal)))
            for e in mine {
                guard let kcal = e.nutrients.kcal, kcal > 0 else { continue }
                if e.loggedBy != nil {
                    if let last = aiSpans.last, last.to == at { aiSpans[aiSpans.count - 1].to = at + kcal } else { aiSpans.append(Span(from: at, to: at + kcal)) }
                }
                at += kcal
            }
        }
        aiKcal = NutritionMath.sum(entries.filter { $0.loggedBy != nil }.map(\.nutrients)).totals.kcal
    }
}

extension DiaryDay {
    public var scale: DayScale { DayScale(entries) }
}
