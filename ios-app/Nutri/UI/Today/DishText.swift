// The words of a dish: the line of its ingredients, each ingredient, and how much of it is an estimate. The same as on the site (Today.tsx,
// dish.ts). No SwiftUI here: tested without a phone.
import Foundation
import NutriKit

enum DishText {
    /// "5 ingredients"
    static func count(_ n: Int) -> String { String(localized: "\(n) ingredients") }
    /// What VoiceOver says on the line that opens them: "3 ingredients: Buckwheat with a chicken patty".
    static func toggle(_ entry: DiaryEntry) -> String { count(entry.components.count) + ": " + entry.name }

    /// The word after the signature or under the name: an estimate as a whole, or of a dish only some of its ingredients. nil: neither.
    static func guess(_ entry: DiaryEntry) -> String? {
        if entry.isWholeGuess { return String(localized: "estimate") }
        return entry.isEstimated ? String(localized: "partly an estimate") : nil
    }

    static func kcal(_ part: DishPart) -> MarkedNumber { NumberText.app.marked(part.nutrients.kcal, .entry(isEstimated: part.isEstimated)) }
    /// "150 g · P 4 · F 0.4 · C 42"
    static func subtitle(_ part: DishPart) -> String {
        Wording.amount(part.grams, unit: "g") + " · " + EntryText.macros(part.nutrients)
    }
    /// "Teriyaki sauce, 30 grams, about 27 kilocalories, AI estimate"
    static func spoken(_ part: DishPart) -> String {
        var words = [part.name, Wording.spokenGrams(NumberText.roundedGrams(part.grams)), Wording.spoken(kcal(part), Wording.spokenKcal)]
        for n in [Nutrient.protein, .fat, .carbs] {
            words.append(String(localized: "\(n.title): \(Wording.spoken(NumberText.app.marked(part.nutrients[n], digits: 1), Wording.spokenGrams))"))
        }
        if part.isEstimated { words.append(String(localized: "AI estimate")) }
        return words.joined(separator: ", ")
    }

    /// The vitamins and minerals of one ingredient in its amount, by groups, the richest first: only those with a daily norm, so that the list
    /// stays short (the rest is on the page of the day). Empty: it knows none.
    static func vitamins(_ part: DishPart, catalogue: NutrientCatalogue, norms: [String: NutrientNorm]) -> [NutrientTable.OtherGroup] {
        let amounts = (part.micros ?? [:]).filter { (norms[$0.key]?.value ?? 0) > 0 && $0.value > 0 }
        return FoodComposition(catalogue, amounts: amounts, norms: norms).groups.filter { $0.group == .vitamins || $0.group == .minerals }
    }
    /// Its vitamins are an estimate or those of similar foods: "≈".
    static func isApproximate(_ part: DishPart) -> Bool { part.isEstimated || !part.similar.isEmpty }
}

extension NumberText {
    /// Grams as they are shown: a tenth at most.
    static func roundedGrams(_ g: Double) -> Double { (g * 10).rounded() / 10 }
}
