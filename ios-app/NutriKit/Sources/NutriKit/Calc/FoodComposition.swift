import Foundation

// The whole composition of one amount of a food or one portion of a recipe, against the daily norms: the card of a food on the site
// (Nutrients.tsx, `Groups`). The same rules as everywhere: what is not known is not there, never 0; what only a part of a dish knows has "≥".

public struct FoodComposition: Hashable, Sendable {
    /// Vitamins and minerals first, then fats, carbohydrates, protein and the rest: the order of the site.
    public static let order: [NutrientCatalogue.Group] = [.vitamins, .minerals, .fats, .carbs, .protein, .general]

    /// Only the groups that have something; in each the richest against its norm first, then those without a norm.
    public let groups: [NutrientTable.OtherGroup]
    /// Some value is known only for a part of the dish.
    public let hasLowerBounds: Bool

    /// - Parameters:
    ///   - amounts: by the codes of the catalogue, for the amount itself; unknown ones are left out.
    ///   - partial: known only for some ingredients of a dish, for the amount itself: there is at least so much. Nothing of 0: "at least 0" says nothing.
    public init(_ catalogue: NutrientCatalogue, amounts: [String: Double], partial: [String: PartialAmount] = [:], norms: [String: NutrientNorm]) {
        var sums: [String: NutrientSum] = [:]
        func percent(_ code: String, _ value: Double) -> Double? { norms[code]?.value.flatMap { $0 > 0 ? value / $0 * 100 : nil } }
        for (code, value) in amounts where value.isFinite {
            sums[code] = NutrientSum(value: value, known: .entries(1, of: 1), percent: percent(code, value))
        }
        // "One of two": only a part of the dish knows it.
        for (code, part) in partial where sums[code] == nil && part.value > 0 && part.value.isFinite {
            sums[code] = NutrientSum(value: part.value, coverage: part.coverage, known: .entries(1, of: 2), percent: percent(code, part.value))
        }
        let names = Dictionary(catalogue.groups.map { ($0.group, $0.name) }) { a, _ in a }
        /// Against its norm: the share; without a norm, after all those with one.
        func rank(_ r: NutrientRow) -> Double { r.norm?.value != nil ? r.percent ?? -1 : -1 }
        var made: [NutrientTable.OtherGroup] = []
        for group in Self.order {
            let items: [NutrientCatalogue.Item] = catalogue.nutrients.filter { $0.group == group && !$0.isCombined && sums[$0.code] != nil }
            let known: [NutrientRow] = items.map { NutrientRow($0, sum: sums[$0.code], norm: norms[$0.code]) }.filter { $0.value != nil }
            let rows: [NutrientRow] = known.stablySorted { a, b in rank(a) > rank(b) }
            guard !rows.isEmpty, let name = names[group] else { continue }
            let asked: [String] = FoodComposition.asked[group] ?? []
            let highlights: [NutrientRow]
            if group == .vitamins || group == .minerals {
                highlights = Array(rows.filter { $0.percent != nil }.prefix(2))
            } else {
                highlights = asked.compactMap { code in rows.first { $0.item.code == code } }
            }
            made.append(NutrientTable.OtherGroup(group: group, name: name, rows: rows, highlights: highlights))
        }
        groups = made
        hasLowerBounds = made.contains { g in g.rows.contains { $0.isLowerBound } }
    }

    /// An amount of a food: its values in 100 g or ml times the grams.
    public init(_ catalogue: NutrientCatalogue, per100 micros: [String: Double], grams: Double, norms: [String: NutrientNorm]) {
        self.init(catalogue, amounts: micros.mapValues { $0 * grams / 100 }, norms: norms)
    }
    /// A portion of a recipe. nil: the recipe came without vitamins, from the list or from an older server.
    public init?(_ catalogue: NutrientCatalogue, recipe: Recipe, norms: [String: NutrientNorm]) {
        guard recipe.micros != nil || recipe.microsPartial != nil else { return nil }
        let k = recipe.servingGrams / 100
        self.init(catalogue, amounts: (recipe.micros ?? [:]).mapValues { $0 * k },
                  partial: (recipe.microsPartial ?? [:]).mapValues { PartialAmount(value: $0.value * k, coverage: $0.coverage) }, norms: norms)
    }

    public var isEmpty: Bool { groups.isEmpty }

    /// What is asked about most, under the name of a folded group. Vitamins and minerals show the richest ones instead.
    static let asked: [NutrientCatalogue.Group: [String]] = [.carbs: ["fiber_g", "sugars_g"], .fats: ["sat_fat_g", "omega3_g"],
                                                             .protein: ["protein_g", "leucine_g"], .general: ["water_g", "caffeine_mg"]]
}

/// How much of protein, fibre, sugars, saturated fat and salt a food has, in words: for a server without the score. The limits are those of
/// food labels: the EU rules for "low" and "high" (Regulation 1924/2006), and the UK traffic lights for sugars, saturated fat and salt.
/// For drinks they are half as high. The same as `facts` of the site.
public enum FoodLevel: String, Hashable, Sendable {
    case low, medium, high

    public struct Line: Hashable, Sendable {
        public enum Kind: Hashable, Sendable { case protein, fiber, vitamins, sugars, saturatedFat, salt }
        public let kind: Kind
        /// nil: unknown.
        public let level: FoodLevel?
        /// Vitamins only: the richest, at least 15% of the norm in 100 g, three at most.
        public let richest: [NutrientCatalogue.Item]
    }

    /// - Parameters:
    ///   - micros: in 100 g or ml, with the norms and the catalogue: then the vitamins have a line too.
    public static func lines(_ food: Food, micros: [String: Double]?, norms: [String: NutrientNorm]?, catalogue: NutrientCatalogue?) -> [Line] {
        let p = food.per100, k = food.basis == .ml ? 0.5 : 1
        func level(_ v: Double?, _ low: Double, _ high: Double) -> FoodLevel? { v.map { $0 <= low ? .low : $0 > high ? .high : .medium } }
        var out: [Line] = []
        if let kcal = p.kcal, kcal >= 5 {
            let protein = p.protein.map { $0 * 4 / kcal }, fiber = p.fiber.map { $0 * 100 / kcal }
            out.append(Line(kind: .protein, level: protein.map { $0 >= 0.2 ? .high : $0 >= 0.12 ? .medium : .low }, richest: []))
            out.append(Line(kind: .fiber, level: fiber.map { $0 >= 3 ? .high : $0 >= 1.5 ? .medium : .low }, richest: []))
        }
        if let micros, let norms, let catalogue {
            let rich = catalogue.nutrients.compactMap { item -> (NutrientCatalogue.Item, Double)? in
                guard item.group == .vitamins || item.group == .minerals, !item.isCombined, let norm = norms[item.code], norm.riskLimit == nil,
                      let need = norm.value, need > 0, let v = micros[item.code], v / need >= 0.15 else { return nil }
                return (item, v / need)
            }.stablySorted { $0.1 > $1.1 }
            out.append(Line(kind: .vitamins, level: rich.isEmpty ? .low : nil, richest: rich.prefix(3).map(\.0)))
        }
        out.append(Line(kind: .sugars, level: level(p.sugars, 5 * k, 22.5 * k), richest: []))
        out.append(Line(kind: .saturatedFat, level: level(p.saturatedFat, 1.5 * k, 5 * k), richest: []))
        out.append(Line(kind: .salt, level: level(p.salt, 0.3, 1.5 * k), richest: []))
        return out
    }
}
