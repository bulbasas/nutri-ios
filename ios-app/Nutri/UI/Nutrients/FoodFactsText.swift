// The words of the card of a food: the score, the composition in words, the lines of a label, the source. The same as on the site
// (Nutrients.tsx: Score, facts, Base, FoodFacts). Neutral: the score describes the composition, it does not say "allowed" or "forbidden".
// No SwiftUI here: tested on Linux.
import Foundation
import NutriKit

enum FoodFactsText {
    // MARK: The score

    /// "91", "—".
    static func value(_ score: FoodScore) -> String { NumberText.app(score.value) }
    /// The question of a part.
    static func question(_ key: FoodScore.Part.Key) -> String {
        switch key {
        case .proteinFiber: String(localized: "Protein and fibre")
        case .micronutrients: String(localized: "Vitamins and minerals")
        case .sugarSatFat: String(localized: "Sugars and saturated fat")
        case .salt: String(localized: "Salt")
        default: key.rawValue
        }
    }
    /// "24 / 25", "— / 25"
    static func points(_ part: FoodScore.Part) -> String { NumberText.app(part.points) + " / " + NumberText.app(part.max) }

    /// The reason of the points is the composition itself: "protein: 3.1 g, fibre: 1.3 g per 100 kcal".
    static func why(_ part: FoodScore.Part, catalogue: NutrientCatalogue?) -> String {
        let v = part.values
        switch part.key {
        case .proteinFiber: return String(localized: "protein: \(grams(v.protein)), fibre: \(grams(v.fiber)) per 100 kcal")
        case .salt: return v.saltPer100kcal == nil ? String(localized: "unknown") : String(localized: "\(grams(v.saltPer100kcal)) per 100 kcal")
        case .sugarSatFat:
            let share = part.reason == "natural_sugar"
                ? String(localized: "the sugar is natural, from fruit, vegetables or milk; saturated fat \(percent(v.satFatPercent)) of the calories")
                : String(localized: "share of the calories: sugars \(percent(v.sugarPercent)), saturated fat \(percent(v.satFatPercent))")
            // The database does not tell added sugar from natural: it has to be said where the sugar took points.
            guard v.sugarKind == "total", part.reason.contains("sugar"), part.reason != "natural_sugar" else { return share }
            return share + ". " + String(localized: "The databases do not tell added sugar from natural, so all of it counts")
        case .micronutrients:
            guard part.points != nil else { return String(localized: "\(v.known ?? 0) of \(v.total ?? 20) known") }
            let top = v.top.compactMap { top in
                catalogue?.nutrients.first { $0.code == top.code }.map { $0.name.inside(.app) + " " + NumberText.app.percent(top.percent) }
            }
            guard !top.isEmpty else { return String(localized: "few vitamins and minerals") }
            let mostly = part.reason == "little" ? String(localized: "few vitamins and minerals") + ", " + String(localized: "mostly") : String(localized: "mostly")
            return mostly + ": " + top.joined(separator: ", ")
        default: return ""
        }
    }

    /// "There is no number, some data is missing: protein, fibre." nil: there is a number, or nothing is said to be missing.
    static func missing(_ score: FoodScore) -> String? {
        guard score.value == nil else { return nil }
        let names = score.missing.map { code -> String in
            if code == FoodScore.Part.Key.micronutrients.rawValue { return String(localized: "Vitamins and minerals").lowercased(with: AppLanguage.app.locale) }
            return Nutrient(rawValue: code)?.title.lowercased(with: AppLanguage.app.locale) ?? code
        }
        var seen: Set<String> = []
        let list = names.filter { seen.insert($0).inserted }.joined(separator: ", ")
        return list.isEmpty ? nil : String(localized: "There is no number, some data is missing: \(list).")
    }
    /// Why a food has no score at all. nil: it has parts, or the server does not say.
    static func noNumber(_ score: FoodScore) -> String? {
        guard score.parts.isEmpty, let reason = score.reason else { return nil }
        return switch reason {
        case .littleEnergy: String(localized: "Almost no calories, so there is no number.")
        case .smallAmounts: String(localized: "This is eaten by the gram, so there is no number.")
        case .alcohol: String(localized: "The score says nothing about alcohol, so there is no number.")
        case .babyFood: String(localized: "The norms are those of adults, so there is no number for baby food.")
        default: nil
        }
    }
    /// For VoiceOver on the head of the score: "Composition score, 91 of 100".
    static func spoken(_ score: FoodScore) -> String {
        String(localized: "Composition score") + ", " + (score.value == nil ? String(localized: "unknown") : value(score) + " " + String(localized: "of 100"))
    }

    // MARK: The composition in words, for a server without the score

    static func title(_ kind: FoodLevel.Line.Kind) -> String {
        switch kind {
        case .protein: String(localized: "Protein")
        case .fiber: String(localized: "Fibre")
        case .vitamins: String(localized: "Vitamins and minerals")
        case .sugars: String(localized: "Sugars")
        case .saturatedFat: String(localized: "Saturated fat")
        case .salt: String(localized: "Salt")
        }
    }
    /// "high", "unknown", "mostly: vitamin C, iron".
    static func level(_ line: FoodLevel.Line) -> String {
        if !line.richest.isEmpty { return String(localized: "mostly") + ": " + line.richest.map { $0.name.inside(.app) }.joined(separator: ", ") }
        return switch line.level {
        case .low: String(localized: "level.low")
        case .medium: String(localized: "level.medium")
        case .high: String(localized: "level.high")
        case nil: String(localized: "unknown")
        }
    }

    // MARK: The lines of a label

    /// The lines of a food label, in its order. Saturated fat and sugars are a part of the line above them.
    static let label: [Nutrient] = [.kcal, .protein, .fat, .saturatedFat, .carbs, .sugars, .fiber, .salt]
    static func labelTitle(_ n: Nutrient) -> String {
        switch n {
        case .saturatedFat: String(localized: "of which saturates")
        case .sugars: String(localized: "of which sugars")
        default: n.title
        }
    }
    /// "≈ 12.6 g", "—". Calories whole, salt with two decimals, the rest with one.
    static func labelValue(_ n: Nutrient, _ value: Double?, isEstimate: Bool) -> MarkedNumber {
        NumberText.app.marked(value, isEstimate ? .estimate : .exact, digits: n == .kcal ? 0 : n == .salt ? 2 : 1)
    }
    static func unit(_ n: Nutrient) -> String { n == .kcal ? Wording.kcal : Wording.gram }
    /// "In 150 g", "In 250 ml"
    static func amount(_ grams: Double, of food: Food) -> String { String(localized: "In \(FoodText.amount(grams, of: food))") }

    // MARK: The source

    /// Next to "Composition": the database and the number of the food in it; an own food says so.
    static func source(_ details: FoodDetails?, of food: Food) -> String? {
        if let line = details?.sourceLine { return line }
        return food.isMine ? String(localized: "Own food") : food.attribution
    }
    /// What was changed, in the language of the app where there is a translation; the server's English for the other sources and in English.
    /// CC BY and ODbL ask for it.
    static func changes(_ details: FoodDetails) -> String? {
        guard let english = details.source?.changes else { return nil }
        guard AppLanguage.app != .en, let source = details.dataSource else { return english }
        if source.isUSDA { return String(localized: "source.changes.usda") }
        return switch source.rawValue {
        case "frida": String(localized: "source.changes.frida")
        case "off": String(localized: "source.changes.off")
        default: english
        }
    }

    private static func grams(_ value: Double?) -> String {
        value == nil ? String(localized: "unknown") : NumberText.app.significant(value) + "\u{A0}" + Wording.gram
    }
    private static func percent(_ value: Double?) -> String { value == nil ? String(localized: "unknown") : NumberText.app.percent(value) }
}
