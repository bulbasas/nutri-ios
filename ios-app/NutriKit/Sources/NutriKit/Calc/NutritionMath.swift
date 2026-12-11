import Foundation

/// The diary's arithmetic, the same as on the server (util.ts, core.ts), so a number does not jump when the server's answer arrives.
public enum NutritionMath {
    /// To a whole number, halves up (JavaScript's Math.round, which the server uses).
    public static func round(_ v: Double) -> Double {
        let down = v.rounded(.down)
        return v - down >= 0.5 ? down + 1 : down
    }
    public static func round(_ v: Double, digits: Int) -> Double {
        let k = pow(10, Double(digits))
        return round(v * k) / k
    }
    /// As values are stored: whole calories, the rest to 0.1 g.
    public static func round(_ v: Double, _ n: Nutrient) -> Double { n == .kcal ? round(v) : round(v, digits: 1) }

    /// Nutrients of `quantity` g (ml) as the server will store them. Unknown stays unknown.
    public static func scale(_ per100: Nutrients, quantity: Double) -> Nutrients {
        per100.mapKnown { n, v in round(v * quantity / 100, n) }
    }
    /// The same without rounding, for a preview while the amount is being typed and for sums.
    public static func exact(_ per100: Nutrients, quantity: Double) -> Nutrients {
        per100.mapKnown { _, v in v * quantity / 100 }
    }

    /// A nutrient no row knows is nil, never 0; no rows at all is 0 (nothing eaten). `incomplete`: at least one row does not know it,
    /// so the total counts only the others and is a lower bound.
    public static func sum(_ rows: [Nutrients]) -> (totals: Nutrients, incomplete: [Nutrient]) {
        var totals = Nutrients()
        var incomplete: [Nutrient] = []
        for n in Nutrient.allCases {
            let known = rows.compactMap { $0[n] }
            totals[n] = !rows.isEmpty && known.isEmpty ? nil : round(known.reduce(0, +), n)
            if known.count < rows.count { incomplete.append(n) }
        }
        return (totals, incomplete)
    }

    /// Target minus eaten; unknown when either is. Activity is not part of it.
    public static func remaining(goals: Goals?, totals: Nutrients) -> Nutrients? {
        guard let goals else { return nil }
        var out = Nutrients()
        for n in Nutrient.main { if let goal = goals[n], let eaten = totals[n] { out[n] = round(goal - eaten) } }
        return out
    }

    /// The calories a meal usually takes out of a daily target, to 10 kcal: breakfast 25-30 %, lunch 30-35 %, dinner 25-30 %, snack 5-10 %.
    public static func recommendedCalories(for meal: Meal, goalKcal: Double?) -> ClosedRange<Double>? {
        guard let goal = goalKcal, goal > 0 else { return nil }
        let share: (Double, Double) = switch meal {
        case .breakfast, .dinner: (0.25, 0.3)
        case .lunch: (0.3, 0.35)
        case .snack: (0.05, 0.1)
        }
        return round(goal * share.0 / 10) * 10 ... round(goal * share.1 / 10) * 10
    }
}

extension DiaryDay {
    /// The part of the day's energy a macro gives, 0...1. nil when the macro or the calories are unknown or known only in part:
    /// a share of a total that is too low would mislead.
    public func energyShare(of n: Nutrient) -> Double? {
        let perGram: Double = n == .fat ? 9 : 4
        guard [.protein, .fat, .carbs].contains(n), let v = totals[n], let kcal = totals.kcal, kcal > 0, !isIncomplete(n), !isIncomplete(.kcal)
        else { return nil }
        return v * perGram / kcal
    }

    /// The one line about the day above the meals. The texts belong to the app.
    public enum Advice: Hashable, Sendable {
        case pastDay, noGoal, nothingLogged
        /// Some calories are unknown: nothing can be said about the target.
        case unknownCalories
        case overTarget(by: Double)
        case onTarget
        case littleProtein(eaten: Double, goal: Double)
        case left(Double)
    }
    /// `hour` is the hour of the profile's clock (`DiaryClock.hour`).
    public func advice(hour: Int) -> Advice {
        guard date == today else { return .pastDay }
        guard let goals, let goal = goals.kcal, goal > 0 else { return .noGoal }
        guard !entries.isEmpty else { return .nothingLogged }
        guard let eaten = totals.kcal, !isIncomplete(.kcal) else { return .unknownCalories }
        if eaten > goal * 1.05 { return .overTarget(by: eaten - goal) }
        if eaten >= goal * 0.92 { return .onTarget }
        if hour >= 14, let target = goals.protein, target > 0, let protein = totals.protein, !isIncomplete(.protein), protein < target * 0.5 {
            return .littleProtein(eaten: protein, goal: target)
        }
        return .left(goal - eaten)
    }
}

/// Label arithmetic that does not add up. Warnings only: the person decides. Same checks as `labelWarnings` on the server.
public enum LabelWarning: Hashable, Sendable {
    /// The stated energy is over 15 % away from what the macros give: check per 100 g against per serving, and kJ against kcal.
    case energyMismatch(stated: Double, calculated: Double)
    case macrosOver100
    case sugarsOverCarbs
    case saturatedOverFat
    /// More than 900 kcal per 100 g does not exist: probably kJ.
    case energyImpossible

    public static func check(_ per100: Nutrients) -> [LabelWarning] {
        var w: [LabelWarning] = []
        if let kcal = per100.kcal, let p = per100.protein, let f = per100.fat, let c = per100.carbs {
            let fiber = per100.fiber
            let calculated = 4 * p + 9 * f + 4 * c + 2 * (fiber ?? 0)
            // Unknown fiber makes the calculated energy a lower bound: more than it is a mismatch only beyond what the rest of 100 g could add.
            let room = fiber == nil ? 2 * max(0, 100 - p - f - c) : 0
            let off = kcal > calculated ? kcal - calculated - room : calculated - kcal
            if kcal > 20, off / kcal > 0.15 { w.append(.energyMismatch(stated: kcal, calculated: NutritionMath.round(calculated))) }
            if p + f + c + (fiber ?? 0) > 101 { w.append(.macrosOver100) }
        }
        if let s = per100.sugars, let c = per100.carbs, s > c + 0.5 { w.append(.sugarsOverCarbs) }
        if let s = per100.saturatedFat, let f = per100.fat, s > f + 0.5 { w.append(.saturatedOverFat) }
        if let kcal = per100.kcal, kcal > 900 { w.append(.energyImpossible) }
        return w
    }
}
