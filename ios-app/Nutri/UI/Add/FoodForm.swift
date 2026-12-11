import Foundation
import NutriKit

/// What the form of an own food holds: typed by hand, or read from a label and then checked. Empty fields stay unknown.
struct FoodForm: Hashable {
    var name: String
    var brand: String
    var barcode: String
    var basis: FoodBasis
    var nutrients: NutrientInputs
    /// The weight of one portion, if the person knows it.
    var serving: NumberInput
    private let servingName: String

    init(_ draft: FoodDraft = FoodDraft()) {
        name = draft.name
        brand = draft.brand ?? ""
        barcode = draft.barcode ?? ""
        basis = draft.basis
        nutrients = NutrientInputs(draft.per100)
        serving = NumberInput(draft.portions.first?.grams, limit: 5_000, allowsZero: false)
        servingName = draft.portions.first?.name ?? String(localized: "portion")
    }

    var draft: FoodDraft {
        FoodDraft(name: name, brand: brand.isEmpty ? nil : brand, barcode: Barcode.normalized(barcode), basis: basis, per100: nutrients.values,
                  portions: serving.value.map { [FoodPortion(name: servingName, grams: $0)] } ?? [])
    }
    /// The code has to be 8-14 digits; an empty one is fine.
    var isBarcodeWrong: Bool { !barcode.allSatisfy(\.isWhitespace) && Barcode.normalized(barcode) == nil }
    var canSave: Bool { draft.canSave && nutrients.isValid && serving.problem == nil && !isBarcodeWrong }
    /// The first thing that is missing.
    var missing: String? {
        if name.allSatisfy(\.isWhitespace) { return String(localized: "Give the product a name.") }
        if nutrients[.kcal].isEmpty { return String(localized: "Enter the calories.") }
        return canSave ? nil : String(localized: "Check the marked fields.")
    }
}

extension LabelWarning {
    var text: String {
        switch self {
        case .energyMismatch(let stated, let calculated):
            String(localized: "\(NumberText.app(stated)) kcal is entered, but the protein, fat and carbs give \(NumberText.app(calculated)) kcal. Check whether the values are per 100 g and whether it is kcal, not kJ.")
        case .macrosOver100: String(localized: "Protein, fat and carbs together are more than 100 g per 100 g.")
        case .sugarsOverCarbs: String(localized: "There is more sugar than carbs.")
        case .saturatedOverFat: String(localized: "There is more saturated fat than fat.")
        case .energyImpossible: String(localized: "More than 900 kcal per 100 g is impossible: probably these are kJ.")
        }
    }
}

extension LabelReading {
    /// What the person has to answer before the numbers can be used.
    var needsAnswer: Bool { !printed.isEmpty && (issues.contains(.basisUnknown) || issues.contains(.servingWeightUnknown)) }

    /// What to say over the form.
    var notes: [String] {
        var out: [String] = []
        if per100.isEmpty { out.append(String(localized: "The table could not be read. Enter the values by hand or take the photo again.")) }
        for issue in issues {
            switch issue {
            case .convertedFromServing(let grams): out.append(String(localized: "The label gives the values per portion of \(NumberText.app(grams, digits: 1)) g. They are counted over to 100 g."))
            case .energyFromKilojoules: out.append(String(localized: "The calories are counted from kilojoules."))
            case .saltFromSodium: out.append(String(localized: "The salt is counted from sodium."))
            case .noTable, .basisUnknown, .servingWeightUnknown, .unclear: break
            }
        }
        return out
    }
    /// The words under the name of a field. `value`: what stands in the field now.
    func detail(_ nutrient: Nutrient, value: Double?) -> String? {
        if let read = per100[nutrient] {
            guard value.map({ abs($0 - read) < 0.06 }) ?? false else { return nil }
            return upperBounds.contains(nutrient) ? String(localized: "from the label: less than this") : String(localized: "from the label")
        }
        return value == nil && issues.contains(.unclear(nutrient)) ? String(localized: "could not be read") : nil
    }
}
