import Foundation
import NutriKit

/// What the recipe form holds: the text of every field as typed, so nothing is lost when the server cannot be reached.
struct RecipeForm: Hashable {
    struct Ingredient: Hashable, Identifiable {
        let item: RecipeDraft.Item
        var grams: NumberInput
        var id: String { item.id }
        /// An estimate of an AI without a food of the database: only its weight can be changed here.
        var isEstimate: Bool { item.foodID == nil }
        var nutrients: Nutrients { grams.value.map { NutritionMath.exact(item.per100, quantity: $0) } ?? Nutrients() }
        var kcal: MarkedNumber { NumberText.app.marked(nutrients.kcal, .entry(isEstimated: isEstimate)) }

        init(_ item: RecipeDraft.Item) {
            self.item = item
            grams = .ingredient(item.grams > 0 ? item.grams : nil)
        }
    }
    /// What has to be filled in before saving.
    enum Missing: Hashable { case name, servings, yield, ingredients, weight(of: String), tooMany }

    static let maxIngredients = 40
    static let maxText = 5_000

    var name: String
    var servings: NumberInput
    /// Empty: the sum of the ingredients.
    var yield: NumberInput
    var instructions: String
    var ingredients: [Ingredient]

    init(_ recipe: Recipe? = nil) {
        let draft = recipe.map { RecipeDraft($0) } ?? RecipeDraft()
        name = draft.name
        servings = NumberInput(draft.servings, limit: 100, allowsZero: false)
        yield = NumberInput(draft.yieldGrams, limit: 50_000, allowsZero: false)
        instructions = draft.instructions ?? ""
        ingredients = draft.items.map { Ingredient($0) }
    }

    mutating func add(_ food: Food, grams: Double) { ingredients.append(Ingredient(RecipeDraft.Item(food: food, grams: grams))) }

    var missing: Missing? {
        if name.allSatisfy(\.isWhitespace) { return .name }
        if servings.value == nil { return .servings }
        if ingredients.isEmpty { return .ingredients }
        // An ingredient without a weight would be left out of the saved recipe without a word.
        if let empty = ingredients.first(where: { $0.grams.value == nil }) { return .weight(of: empty.item.name) }
        if ingredients.count > Self.maxIngredients { return .tooMany }
        return yield.problem == nil ? nil : .yield
    }

    var draft: RecipeDraft {
        RecipeDraft(name: name, servings: servings.value ?? 1, yieldGrams: yield.value, instructions: instructions, items: ingredients.map { ingredient in
            var item = ingredient.item
            item.grams = ingredient.grams.value ?? 0
            return item
        })
    }
    /// Calories of one portion: follows every digit. Unknown when one ingredient does not know its own, as on the server.
    var kcalPerServing: MarkedNumber {
        guard servings.value != nil, ingredients.allSatisfy({ $0.grams.value != nil }) else { return NumberText.app.marked(nil) }
        return NumberText.app.marked(draft.caloriesPerServing, .sum(isIncomplete: false, hasEstimates: ingredients.contains(where: \.isEstimate)))
    }
    var ingredientGrams: Double { draft.ingredientGrams }
}

extension RecipeForm.Missing {
    var text: String {
        switch self {
        case .name: String(localized: "Give the recipe a name.")
        case .servings: String(localized: "Say how many portions it makes.")
        case .yield: String(localized: "Check the weight of the finished dish.")
        case .ingredients: String(localized: "Add at least one ingredient.")
        case .weight(let name): String(localized: "Enter the weight: \(name).")
        case .tooMany: String(localized: "A recipe has at most 40 ingredients.")
        }
    }
}

/// A recipe in words.
enum RecipeText {
    static func kcal(_ recipe: Recipe) -> MarkedNumber { NumberText.app.marked(recipe.perServing.kcal) }
    /// "kcal per portion · P 32 · F 27 · C 30"
    static func details(_ recipe: Recipe) -> String { String(localized: "kcal per portion") + " · " + EntryText.macros(recipe.perServing) }
    /// "Saved by Claude"; nil: the person did.
    static func author(_ recipe: Recipe) -> String? {
        guard let name = recipe.loggedBy else { return nil }
        // The server says "AI" when the connection is gone: then in the person's language.
        let who = name == "AI" ? String(localized: "AI") : name
        return String(localized: "Saved by \(who)")
    }
    /// "December 3 · 4 portions, 320 g each"
    static func facts(_ recipe: Recipe, today: DiaryDate, timeZone: TimeZone) -> String {
        let date = recipe.createdAt.map { DiaryDate($0, in: timeZone).inWordsShort(today: today) }
        let weight = Wording.amount(NutritionMath.round(recipe.servingGrams), unit: "g")
        return [date, String(localized: "\(count(recipe.servings)), \(weight) each")].compactMap { $0 }.joined(separator: " · ")
    }
    /// "4 portions", "1.5 portions".
    static func count(_ servings: Double) -> String {
        servings == servings.rounded() ? String(localized: "\(Int(servings)) portions") : String(localized: "\(NumberText.app(servings, digits: 1)) portions")
    }
    static func spoken(_ recipe: Recipe) -> String {
        let kcal = Wording.spoken(kcal(recipe), Wording.spokenKcal)
        return ([recipe.name, author(recipe), String(localized: "\(kcal) per portion")].compactMap { $0 } + FoodText.spokenMacros(recipe.perServing))
            .joined(separator: ", ")
    }
    /// Recipes whose names have all these words, in any order and without regard to accents.
    static func matching(_ text: String, in recipes: [Recipe]) -> [Recipe] {
        let words = text.folded.split(whereSeparator: \.isWhitespace).map(String.init)
        return recipes.filter { recipe in
            let name = recipe.name.folded
            return words.allSatisfy { name.contains($0) }
        }
    }
}
private extension String {
    var folded: String { folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
}
