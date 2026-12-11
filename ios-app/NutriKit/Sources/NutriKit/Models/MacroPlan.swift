import Foundation

/// How the calories of a day are shared between protein, fat and carbohydrate. A starting point the person picks, never set by itself.
/// The same four plans and the same grams as on the site (plans.ts).
public enum MacroPlan: String, CaseIterable, Identifiable, Sendable {
    case balanced, protein, lowcarb, keto

    public var id: String { rawValue }

    /// Percent of the calories; nil for anything but protein, fat and carbs. The three give 100 together.
    public func percent(of nutrient: Nutrient) -> Double? {
        let parts: (protein: Double, fat: Double, carbs: Double)
        switch self {
        case .balanced: parts = (20, 30, 50)
        case .protein: parts = (30, 30, 40)
        case .lowcarb: parts = (30, 45, 25)
        case .keto: parts = (25, 70, 5)
        }
        switch nutrient {
        case .protein: return parts.protein
        case .fat: return parts.fat
        case .carbs: return parts.carbs
        default: return nil
        }
    }

    /// The targets of the plan in whole grams: a gram of protein or carbs has 4 kcal, a gram of fat 9.
    /// - Parameter fiber: the target that stays as it was.
    public func goals(kcal: Double, fiber: Double? = nil) -> Goals {
        func grams(_ nutrient: Nutrient, _ energy: Double) -> Double { (kcal * (percent(of: nutrient) ?? 0) / (energy * 100)).rounded() }
        return Goals(kcal: kcal, protein: grams(.protein, 4), fat: grams(.fat, 9), carbs: grams(.carbs, 4), fiber: fiber)
    }

    /// The plan these targets are, to the gram: to show which one is chosen. nil: grams of one's own, or no targets.
    public init?(matching goals: Goals?) {
        guard let goals, let kcal = goals.kcal, kcal > 0 else { return nil }
        let plan = Self.allCases.first {
            let own = $0.goals(kcal: kcal)
            return own.protein == goals.protein && own.fat == goals.fat && own.carbs == goals.carbs
        }
        guard let plan else { return nil }
        self = plan
    }
}

extension Goals {
    /// Calories have a target, and protein, fat and carbs have none: the time to offer a plan.
    public var lacksMacros: Bool {
        func isSet(_ value: Double?) -> Bool { (value ?? 0) > 0 }
        return isSet(kcal) && !isSet(protein) && !isSet(fat) && !isSet(carbs)
    }
}
