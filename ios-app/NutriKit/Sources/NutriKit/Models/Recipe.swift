import Foundation

public struct Recipe: Codable, Hashable, Sendable, Identifiable {
    public struct Item: Codable, Hashable, Sendable {
        /// nil: an ingredient saved by an AI without a catalogue food; its values belong to it alone.
        public var foodID: String?
        public var name: String
        public var grams: Double
        /// For this amount, not per 100.
        public var nutrients: Nutrients

        public init(foodID: String?, name: String, grams: Double, nutrients: Nutrients) {
            self.foodID = foodID; self.name = name; self.grams = grams; self.nutrients = nutrients
        }
        enum CodingKeys: String, CodingKey { case foodID = "food_id", name, grams }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            foodID = c.text(.foodID)
            name = c.text(.name) ?? ""
            grams = c.number(.grams) ?? 0
            nutrients = try Nutrients(from: decoder)
        }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(foodID, forKey: .foodID)
            try c.encode(name, forKey: .name)
            try c.encode(grams, forKey: .grams)
            try nutrients.encode(to: encoder)
        }
    }

    public var id: String
    public var name: String
    public var servings: Double
    /// The weight of the finished dish.
    public var yieldGrams: Double
    public var servingGrams: Double
    public var per100: Nutrients
    public var perServing: Nutrients
    public var instructions: String?
    public var photoID: String?
    /// nil in the list of recipes: only a single recipe comes with its ingredients.
    public var items: [Item]?
    /// The name of the AI connection that saved the recipe; nil: the person did.
    public var loggedBy: String?
    public var createdAt: Date?
    /// Only a single recipe has these (server 0.6.0): the score, and the vitamins in 100 g of the dish. `micros`: known from every ingredient;
    /// `microsPartial`: known from some, so there is at least so much. nil: the list, or an older server.
    public var score: FoodScore?
    public var micros: [String: Double]?
    public var microsPartial: [String: PartialAmount]?
    /// Ingredients that do not say their vitamins have those of these foods.
    public var similar: [SimilarFood]

    public init(id: String, name: String, servings: Double, yieldGrams: Double, per100: Nutrients, instructions: String? = nil,
                photoID: String? = nil, items: [Item]? = nil, loggedBy: String? = nil, createdAt: Date? = nil, score: FoodScore? = nil,
                micros: [String: Double]? = nil, microsPartial: [String: PartialAmount]? = nil, similar: [SimilarFood] = []) {
        self.loggedBy = loggedBy; self.createdAt = createdAt
        self.score = score; self.micros = micros; self.microsPartial = microsPartial; self.similar = similar
        self.id = id; self.name = name; self.servings = servings; self.yieldGrams = yieldGrams; self.per100 = per100
        self.instructions = instructions; self.photoID = photoID; self.items = items
        servingGrams = NutritionMath.round(yieldGrams / servings)
        perServing = NutritionMath.scale(per100, quantity: servingGrams)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, servings, yieldGrams = "yield_g", servingGrams = "serving_g", per100, perServing = "per_serving", instructions
        case photoID = "photo_id", items, loggedBy = "logged_by", createdAt = "created_at", score, micros, microsPartial = "micros_partial", similar
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        name = c.text(.name) ?? ""
        let n = c.number(.servings) ?? 1
        servings = n > 0 ? n : 1
        guard let y = c.number(.yieldGrams), y > 0 else {
            throw DecodingError.dataCorruptedError(forKey: .yieldGrams, in: c, debugDescription: "a recipe needs its weight")
        }
        yieldGrams = y
        per100 = c.maybe(.per100) ?? Nutrients()
        servingGrams = c.number(.servingGrams) ?? NutritionMath.round(yieldGrams / servings)
        perServing = c.maybe(.perServing) ?? NutritionMath.scale(per100, quantity: servingGrams)
        instructions = c.text(.instructions)
        photoID = c.text(.photoID)
        items = c.maybe(.items, [Item].self)
        loggedBy = c.text(.loggedBy)
        createdAt = c.moment(.createdAt)
        score = c.maybe(.score)
        micros = c.amounts(.micros)
        microsPartial = c.byCode(.microsPartial)
        similar = c.list(.similar)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(servings, forKey: .servings)
        try c.encode(yieldGrams, forKey: .yieldGrams)
        try c.encode(servingGrams, forKey: .servingGrams)
        try c.encode(per100, forKey: .per100)
        try c.encode(perServing, forKey: .perServing)
        try c.encodeIfPresent(instructions, forKey: .instructions)
        try c.encodeIfPresent(photoID, forKey: .photoID)
        try c.encodeIfPresent(items, forKey: .items)
        try c.encodeIfPresent(loggedBy, forKey: .loggedBy)
        try c.encodeMoment(createdAt, .createdAt)
        try c.encodeIfPresent(score, forKey: .score)
        try c.encodeIfPresent(micros, forKey: .micros)
        try c.encodeIfPresent(microsPartial, forKey: .microsPartial)
        if !similar.isEmpty { try c.encode(similar, forKey: .similar) }
    }
}

/// A recipe being created or edited. Saving replaces the whole list of ingredients.
public struct RecipeDraft: Codable, Hashable, Sendable {
    public struct Item: Codable, Hashable, Sendable, Identifiable {
        public var id: String
        public var foodID: String?
        public var name: String
        public var grams: Double
        /// Per 100 g or ml: the amount can change and the sum follows.
        public var per100: Nutrients

        public init(food: Food, grams: Double = 100) {
            id = LocalID.make(); foodID = food.id; name = food.name; self.grams = grams; per100 = food.per100
        }
        /// An ingredient without a catalogue food, for example an estimate. The server needs its calories.
        public init(name: String, grams: Double, per100: Nutrients) {
            id = LocalID.make(); foodID = nil; self.name = name; self.grams = grams; self.per100 = per100
        }
        init(_ item: Recipe.Item) {
            id = LocalID.make(); foodID = item.foodID; name = item.name; grams = item.grams
            per100 = item.grams > 0 ? item.nutrients.mapKnown { $1 * 100 / item.grams } : Nutrients()
        }
        public var nutrients: Nutrients { NutritionMath.exact(per100, quantity: grams) }
    }

    public var name: String
    public var servings: Double
    /// nil: the sum of the ingredients.
    public var yieldGrams: Double?
    public var instructions: String?
    public var photoID: FieldChange<String>
    public var items: [Item]

    public init(name: String = "", servings: Double = 1, yieldGrams: Double? = nil, instructions: String? = nil,
                photoID: FieldChange<String> = .keep, items: [Item] = []) {
        self.name = name; self.servings = servings; self.yieldGrams = yieldGrams; self.instructions = instructions
        self.photoID = photoID; self.items = items
    }
    /// For editing a recipe loaded with its ingredients.
    public init(_ recipe: Recipe) {
        let items = (recipe.items ?? []).map(Item.init)
        let raw = items.reduce(0) { $0 + $1.grams }
        self.init(name: recipe.name, servings: recipe.servings, yieldGrams: abs(raw - recipe.yieldGrams) < 1 ? nil : recipe.yieldGrams,
                  instructions: recipe.instructions, items: items)
    }

    public var ingredientGrams: Double { items.reduce(0) { $0 + max(0, $1.grams) } }
    /// Calories of one serving; unknown when one ingredient does not know its own, as the server stores it.
    public var caloriesPerServing: Double? {
        let parts = items.filter { $0.grams > 0 }.map(\.nutrients.kcal)
        guard !parts.isEmpty, servings > 0, !parts.contains(nil) else { return nil }
        return parts.reduce(0) { $0 + ($1 ?? 0) } / servings
    }
    /// An ingredient without a catalogue food loses its saturated fat, sugars and salt when the recipe is saved here: the API does not take them.
    public var hasCustomItems: Bool { items.contains { $0.foodID == nil } }
    public var canSave: Bool {
        let used = items.filter { $0.grams > 0 }
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && servings > 0 && !used.isEmpty && used.count <= 40
            && used.allSatisfy { $0.foodID != nil || $0.per100.kcal != nil }
    }

    /// For a list that comes without the ingredients: what the server has made of this draft looks like this.
    func looksLike(_ r: Recipe) -> Bool {
        let yield = yieldGrams.flatMap { $0 > 0 ? $0 : nil } ?? ingredientGrams
        return r.name == TextNormalizer.clean(name, max: 120) && abs(r.servings - servings) < 0.001 && abs(r.yieldGrams - yield) < 0.5
    }

    var body: JSONValue {
        let text = instructions?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var o: [String: JSONValue] = ["name": .string(TextNormalizer.clean(name, max: 120)), "servings": .number(servings),
                                      "instructions": text.isEmpty ? .null : .string(String(text.prefix(5000)))]
        if let y = yieldGrams, y > 0 { o["yield_g"] = .number(y) }
        photoID.put("photo_id", into: &o) { .string($0) }
        o["items"] = .array(items.filter { $0.grams > 0 }.map { it in
            if let food = it.foodID { return .object(["food_id": .string(food), "grams": .number(it.grams)]) }
            var i: [String: JSONValue] = ["name": .string(TextNormalizer.clean(it.name, max: 120)), "grams": .number(it.grams)]
            for n in [Nutrient.kcal, .protein, .fat, .carbs, .fiber] {
                i[n.rawValue] = .optional(it.nutrients[n].map { NutritionMath.round($0, digits: 2) })
            }
            return .object(i)
        })
        return .object(o)
    }
}
