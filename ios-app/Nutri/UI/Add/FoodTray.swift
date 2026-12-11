import Foundation
import NutriKit

/// Several foods chosen one after another and logged together, with one "Undo": a plate of three things.
struct FoodTray: Hashable {
    struct Item: Hashable, Identifiable {
        /// The date and the meal are set when the tray is logged: they can be changed until then.
        fileprivate(set) var entry: NewEntry
        let food: Food
        var id: String { entry.id }
        var grams: Double { entry.grams ?? 0 }
        var kcal: MarkedNumber { NumberText.app.marked(entry.nutrients.kcal, .entry(isEstimated: entry.isEstimated)) }
    }

    private(set) var items: [Item] = []
    var isEmpty: Bool { items.isEmpty }

    mutating func add(_ food: Food, grams: Double, source: EntrySource = .search, target: AddTarget) {
        items.append(Item(entry: .food(food, grams: grams, date: target.date, meal: target.meal, source: source), food: food))
    }
    mutating func setGrams(_ grams: Double, of id: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let old = items[i].entry
        items[i].entry = .food(items[i].food, grams: grams, date: old.date, meal: old.meal, source: old.source, id: old.id)
    }
    mutating func remove(_ id: String) { items.removeAll { $0.id == id } }

    func entries(for target: AddTarget) -> [NewEntry] {
        items.map { item in
            var entry = item.entry
            entry.date = target.date
            entry.meal = target.meal
            return entry
        }
    }
    /// "≈ 640", "≥ 500", "—".
    var kcal: MarkedNumber {
        let sum = NutritionMath.sum(items.map(\.entry.nutrients))
        return NumberText.app.marked(sum.totals.kcal, .sum(isIncomplete: sum.incomplete.contains(.kcal), hasEstimates: items.contains(where: \.entry.isEstimated)))
    }
}
