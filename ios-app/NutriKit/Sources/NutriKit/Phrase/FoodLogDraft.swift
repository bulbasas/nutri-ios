import Foundation

/// How much was said: "2 больших ложки", "pusė stiklinės", "200 g".
public struct PhraseAmount: Codable, Hashable, Sendable {
    public enum Size: String, Codable, Hashable, Sendable { case small, large }

    public var count: Double
    public var unit: PhraseUnit
    /// The volume of one glass, cup or spoon as the phrase named it: a Russian glass is 200 ml, an English cup 240 ml.
    public var unitMilliliters: Double?
    public var size: Size?
    /// "about 200 g", "2-3 eggs", or a unit that was not said and had to be assumed.
    public var isApproximate: Bool
    /// Nothing was said: "банан" is one piece, "кофе" a cup, "с молоком" what goes into a cup. Its grams are always `.typical`, to be checked.
    public var isAssumed: Bool

    public init(count: Double, unit: PhraseUnit, unitMilliliters: Double? = nil, size: Size? = nil, isApproximate: Bool = false, isAssumed: Bool = false) {
        self.count = count; self.unit = unit; self.unitMilliliters = unitMilliliters; self.size = size; self.isApproximate = isApproximate
        self.isAssumed = isAssumed
    }
}

/// How an amount was named. Kilograms and litres are turned into grams and millilitres.
public enum PhraseUnit: String, Codable, Hashable, Sendable, CaseIterable {
    case gram, milliliter
    /// Whole things: "2 яйца", "3 vnt.", "2 bananas".
    case piece
    /// A slice, a piece cut off, a clove of garlic, a segment of an orange.
    case slice
    case teaspoon, dessertSpoon, tablespoon, glass, cup
    case plate, bowl, portion, scoop, handful, pinch
    case bottle, can, pack
}

/// Foods waiting for the person's yes: from a phrase, a photo of a plate, the AI on the phone or on the server. Nothing is logged by itself.
public struct FoodLogDraft: Hashable, Sendable {
    public enum Confidence: String, Codable, Hashable, Sendable { case low, medium, high }

    /// Where the grams come from. Show "check this" for everything that is not `stated`, `product` or `edited`.
    public enum GramsOrigin: String, Codable, Hashable, Sendable {
        /// Said in grams (or millilitres of a drink).
        case stated
        /// The product's own portion: "2 eggs" at 50 g each.
        case product
        /// A typical weight from the app's table, or any weight of an amount nobody said.
        case typical
        /// An AI's guess from a photo or a phrase.
        case ai
        /// The person has set it.
        case edited
        /// Nobody knows: the person has to say.
        case missing
    }

    public struct Item: Hashable, Sendable, Identifiable {
        public let id: UUID
        /// As it was said or seen: "творога". After a food is chosen show the food's name.
        public var name: String
        public var amount: PhraseAmount?
        /// nil: the amount is not known. g, or ml for a drink.
        public private(set) var grams: Double?
        public private(set) var gramsOrigin: GramsOrigin
        /// An AI's values for `estimateGrams`, used while no food is chosen. Always logged as an estimate.
        public var estimate: Nutrients?
        public var estimateGrams: Double?
        public var confidence: Confidence
        /// Foods of the diary's database that may be this one, the best first.
        public var candidates: [Food]
        public private(set) var selectedFoodID: String?
        public var meal: Meal?
        /// What to ask the server's search, in this order.
        public var searchQueries: [String]
        /// false: the person has unticked it.
        public var isIncluded = true

        public init(name: String, grams: Double?, estimate: Nutrients? = nil, confidence: Confidence = .medium, candidates: [Food] = [],
                    selectedFoodID: String? = nil, amount: PhraseAmount? = nil, gramsOrigin: GramsOrigin? = nil, meal: Meal? = nil,
                    searchQueries: [String] = []) {
            id = UUID()
            self.name = name
            let g = grams.flatMap { $0 > 0 && $0.isFinite ? min($0, 10000) : nil }
            self.grams = g
            self.gramsOrigin = g == nil ? .missing : gramsOrigin ?? .ai
            self.estimate = estimate.flatMap { Self.plausible($0, grams: g) }
            estimateGrams = g
            self.confidence = confidence
            self.candidates = candidates
            self.selectedFoodID = selectedFoodID
            self.amount = amount
            self.meal = meal
            self.searchQueries = searchQueries.isEmpty ? [name] : searchQueries
        }

        /// An estimate without what cannot be: an AI may be wrong by a digit. What is left out is unknown, not zero.
        static func plausible(_ v: Nutrients, grams: Double?) -> Nutrients? {
            var v = v.mapKnown { _, x in x.isFinite && x >= 0 ? x : nil }
            let macros = [v.protein, v.fat, v.carbs].compactMap { $0 }.reduce(0, +)
            if let grams, macros > grams * 1.05 { v.protein = nil; v.fat = nil; v.carbs = nil }
            if let kcal = v.kcal, kcal > min(10000, grams.map { $0 * 9.3 } ?? 10000) { v.kcal = nil }
            if v.kcal == nil, let p = v.protein, let f = v.fat, let c = v.carbs { v.kcal = NutritionMath.round(4 * p + 9 * f + 4 * c, .kcal) }
            return v.isEmpty ? nil : v
        }

        public var food: Food? { candidates.first { $0.id == selectedFoodID } }
        /// The person's choice. nil: none of them, use the estimate if there is one.
        public mutating func select(_ food: Food?) { suggest(food, .high) }
        mutating func suggest(_ food: Food?, _ confidence: Confidence) {
            self.confidence = confidence
            if let food, !candidates.contains(where: { $0.id == food.id }) { candidates.insert(food, at: 0) }
            selectedFoodID = food?.id
            weigh()
        }
        public mutating func setGrams(_ value: Double?) {
            grams = value.flatMap { $0 > 0 && $0.isFinite ? min($0, 10000) : nil }
            gramsOrigin = grams == nil ? .missing : .edited
        }
        /// Works the grams out again for the chosen food, unless the person has set them.
        mutating func weigh() {
            guard gramsOrigin != .edited, var amount else { return }
            // An amount nobody said is chosen again for the food: a drink by its millilitres, the product's own portion.
            // What goes into a cup is in grams or millilitres and stays.
            if amount.isAssumed, amount.unit != .gram, amount.unit != .milliliter {
                amount = .assumed(name, food: food)
                self.amount = amount
            }
            let w = amount.weight(of: name, food: food)
            grams = w.map { min($0.grams, 10000) }
            gramsOrigin = w?.origin ?? .missing
        }

        /// For the current grams. nil: no food and no estimate. An estimate of a thing without a weight counts as it is.
        public var nutrients: Nutrients? {
            if let food { return grams.map { NutritionMath.scale(food.per100, quantity: $0) } }
            guard let estimate else { return nil }
            guard let grams, let base = estimateGrams, base > 0, grams != base else { return estimate }
            return estimate.mapKnown { n, v in NutritionMath.round(v * grams / base, n) }
        }

        /// Why it cannot be logged yet.
        public enum Problem: Hashable, Sendable { case noFood, noGrams, unknownCalories }
        public var problem: Problem? {
            if food != nil { return grams == nil ? .noGrams : nil }
            guard let estimate else { return .noFood }
            return estimate.kcal == nil ? .unknownCalories : nil
        }
        /// Also when the phrase did not say which kind and the ordinary one was taken (`confidence == .low`).
        public var needsCheck: Bool {
            (food == nil ? estimate != nil : confidence == .low) || gramsOrigin == .typical || gramsOrigin == .ai || (gramsOrigin != .edited && amount?.isApproximate == true)
        }
    }

    public var items: [Item]
    /// A sentence of the server's AI for the person, in their language.
    public var comment: String
    public var photoID: String?
    public var source: EntrySource
    /// "вчера", "yesterday": -1. nil when the phrase names no day.
    public var dayOffset: Int?

    public init(items: [Item], comment: String = "", photoID: String? = nil, source: EntrySource, dayOffset: Int? = nil) {
        self.items = items; self.comment = comment; self.photoID = photoID; self.source = source; self.dayOffset = dayOffset
    }

    public var included: [Item] { items.filter(\.isIncluded) }
    /// Everything ticked has a food (or an estimate) and an amount.
    public var canLog: Bool { !included.isEmpty && included.allSatisfy { $0.problem == nil } }
    /// What is known so far; an item without values makes the total incomplete.
    public var totals: (totals: Nutrients, incomplete: [Nutrient]) { NutritionMath.sum(included.map { $0.nutrients ?? Nutrients() }) }

    /// What to give to `DiaryStore.add`. `meal` is for items whose meal was not said. Items that cannot be logged yet are left out.
    /// An item always gives the same id: a button pressed twice logs it once.
    public func entries(date: DiaryDate, meal: Meal) -> [NewEntry] {
        included.compactMap { item in
            guard item.problem == nil else { return nil }
            let m = item.meal ?? meal, id = item.id.uuidString.lowercased()
            if let food = item.food, let grams = item.grams {
                return .food(food, grams: grams, date: date, meal: m, source: source, photoID: photoID, id: id)
            }
            guard let v = item.nutrients, let kcal = v.kcal else { return nil }
            return .quick(name: item.name, kcal: kcal, protein: v.protein, fat: v.fat, carbs: v.carbs, fiber: v.fiber, grams: item.grams,
                          isEstimated: true, date: date, meal: m, source: source, photoID: photoID, id: id)
        }
    }
}
