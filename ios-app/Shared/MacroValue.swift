// Protein, fat and carbs against their targets: what is left and how it is said. No SwiftUI here: tested on Linux. The bars are in Macros.swift.
import Foundation
import NutriKit

/// Protein, fat or carbs of a day against the target. Told apart by name and place first, the color comes second.
struct MacroValue: Identifiable, Hashable, Sendable {
    let nutrient: Nutrient
    let eaten: MarkedNumber
    /// nil: no target, then there is no bar either.
    let goal: Double?
    var id: Nutrient { nutrient }

    /// Protein, fat, carbs.
    static func all(totals: Nutrients, goals: Goals?, incomplete: [Nutrient]) -> [MacroValue] {
        [Nutrient.protein, .fat, .carbs].map { MacroValue($0, totals[$0], goal: goals?[$0], isIncomplete: incomplete.contains($0)) }
    }

    /// Tenths matter only in small numbers: "0.5", but "46".
    init(_ nutrient: Nutrient, _ value: Double?, goal: Double? = nil, isIncomplete: Bool = false) {
        self.init(nutrient: nutrient, eaten: NumberText.app.marked(value, .sum(isIncomplete: isIncomplete), digits: (value ?? 0) < 10 ? 1 : 0),
                  goal: goal.flatMap { $0 > 0 ? $0 : nil })
    }
    init(nutrient: Nutrient, eaten: MarkedNumber, goal: Double?) {
        self.nutrient = nutrient
        self.eaten = eaten
        self.goal = goal
    }

    /// 0...1 of the target.
    var share: Double { goal.map { min(1, max(0, (eaten.value ?? 0) / $0)) } ?? 0 }
    var hasUnknown: Bool { eaten.isUnknown || eaten.certainty == .atLeast }

    /// Whole grams to the target, counted from the rounded numbers the person sees. Up to a tenth over is still the target.
    enum Rest: Hashable, Sendable { case toGo(Double), met, over(Double) }
    /// nil: without a target, and when nothing of what was eaten is known.
    var rest: Rest? {
        guard let goal, let value = eaten.value else { return nil }
        let left = goal.rounded() - value.rounded()
        if left > 0 { return .toGo(left) }
        return left > -0.1 * goal ? .met : .over(-left)
    }
    /// "101 g to go".
    var restText: String? {
        switch rest {
        case .toGo(let grams)?: String(localized: "\(NumberText.app(grams)) g to go")
        case .met?: String(localized: "target met")
        case .over(let grams)?: String(localized: "\(NumberText.app(grams)) g over")
        case nil: nil
        }
    }
    /// "91 %", for averages.
    var percentText: String? {
        guard let goal, let value = eaten.value else { return nil }
        return NumberText.app(value / goal * 100) + "\u{A0}%"
    }

    var spoken: String {
        let amount = Wording.spoken(eaten, Wording.spokenGrams)
        guard let goal else { return String(localized: "\(nutrient.title): \(amount)") }
        return String(localized: "\(nutrient.title): \(amount) of \(NumberText.app(goal))")
    }
}
