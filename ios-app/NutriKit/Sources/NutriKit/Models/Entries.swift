import Foundation

/// A change of one field: left as it is, given a new value, or emptied.
public enum FieldChange<Value: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    case keep
    case set(Value)
    case clear

    public var isKept: Bool { self == .keep }
    func apply(to old: Value?) -> Value? {
        switch self {
        case .keep: old
        case .set(let v): v
        case .clear: nil
        }
    }
    func merged(with later: FieldChange) -> FieldChange { later.isKept ? self : later }
    func put(_ key: String, into o: inout [String: JSONValue], _ json: (Value) -> JSONValue) {
        switch self {
        case .keep: break
        case .set(let v): o[key] = json(v)
        case .clear: o[key] = .null
        }
    }
}

/// A new diary entry with an id made on the phone: sent again after a lost answer, it is not added twice.
/// Create it with `food`, `recipe` or `quick`; the values shown before the server answers follow the server's rules.
public struct NewEntry: Codable, Hashable, Sendable, Identifiable {
    public enum Content: Codable, Hashable, Sendable {
        case food(id: String, grams: Double)
        case recipeServings(id: String, servings: Double)
        case recipeGrams(id: String, grams: Double)
        /// Values for the whole amount; the calories are known.
        case quick(grams: Double?)
    }

    public let id: String
    public var date: DiaryDate
    public var meal: Meal
    public var source: EntrySource
    public private(set) var content: Content
    public private(set) var name: String
    public private(set) var amount: Double
    public private(set) var unit: String
    public private(set) var grams: Double?
    public private(set) var per100: Nutrients?
    public private(set) var nutrients: Nutrients
    public var isEstimated: Bool
    public var note: String?
    public var photoID: String?
    /// Vitamins and the rest for the whole amount, of an entry without a food or a recipe that is logged again. nil: not known.
    public private(set) var micros: [String: Double]? = nil

    /// `grams` of a food from the search, the scanner or the recent list (ml for drinks). A portion is logged by its weight.
    public static func food(_ food: Food, grams: Double, date: DiaryDate, meal: Meal, source: EntrySource = .search, note: String? = nil,
                            photoID: String? = nil, id: String = LocalID.make()) -> NewEntry {
        NewEntry(id: id, date: date, meal: meal, source: source, content: .food(id: food.id, grams: grams), name: food.name, amount: grams,
                 unit: food.basis.rawValue, grams: grams, per100: food.per100, nutrients: NutritionMath.scale(food.per100, quantity: grams),
                 isEstimated: food.isEstimated, note: note, photoID: photoID)
    }
    public static func recipe(_ recipe: Recipe, servings: Double, date: DiaryDate, meal: Meal, note: String? = nil, photoID: String? = nil,
                              id: String = LocalID.make()) -> NewEntry {
        let grams = servings * recipe.yieldGrams / recipe.servings
        return NewEntry(id: id, date: date, meal: meal, source: .recipe, content: .recipeServings(id: recipe.id, servings: servings),
                        name: recipe.name, amount: servings, unit: "serving", grams: grams, per100: recipe.per100,
                        nutrients: NutritionMath.scale(recipe.per100, quantity: grams), isEstimated: false, note: note, photoID: photoID)
    }
    public static func recipe(_ recipe: Recipe, grams: Double, date: DiaryDate, meal: Meal, note: String? = nil, photoID: String? = nil,
                              id: String = LocalID.make()) -> NewEntry {
        NewEntry(id: id, date: date, meal: meal, source: .recipe, content: .recipeGrams(id: recipe.id, grams: grams), name: recipe.name,
                 amount: grams, unit: "g", grams: grams, per100: recipe.per100, nutrients: NutritionMath.scale(recipe.per100, quantity: grams),
                 isEstimated: false, note: note, photoID: photoID)
    }
    /// Quick calories or an estimate: values for the whole amount, unknown ones left out. The server takes no saturated fat, sugars or salt here.
    public static func quick(name: String, kcal: Double, protein: Double? = nil, fat: Double? = nil, carbs: Double? = nil, fiber: Double? = nil,
                             grams: Double? = nil, isEstimated: Bool = false, date: DiaryDate, meal: Meal, source: EntrySource = .manual,
                             note: String? = nil, photoID: String? = nil, id: String = LocalID.make()) -> NewEntry {
        NewEntry(id: id, date: date, meal: meal, source: source, content: .quick(grams: grams), name: TextNormalizer.clean(name, max: 120),
                 amount: grams ?? 1, unit: grams != nil ? "g" : "serving", grams: grams, per100: nil,
                 nutrients: Nutrients(kcal: kcal, protein: protein, fat: fat, carbs: carbs, fiber: fiber), isEstimated: isEstimated,
                 note: note, photoID: photoID)
    }

    /// A part of a meal eaten before, again, in `grams`: a food or a recipe by its id, so the server counts it as it does every time. A free entry
    /// keeps all it knows, also saturated fat, sugars, salt and the vitamins; `grams` nil takes it whole. `nutrients` and `micros` are for the
    /// new amount. For "What fills the gaps".
    public static func again(name: String, foodID: String?, recipeID: String?, grams: Double?, unit: String = "g", nutrients: Nutrients,
                             micros: [String: Double]?, isEstimated: Bool, date: DiaryDate, meal: Meal, source: EntrySource = .manual,
                             id: String = LocalID.make()) -> NewEntry {
        let per100 = grams.flatMap { $0 > 0 ? NutritionMath.exact(nutrients, quantity: 100 * 100 / $0) : nil }
        if let foodID, let grams {
            return NewEntry(id: id, date: date, meal: meal, source: source, content: .food(id: foodID, grams: grams), name: name, amount: grams,
                            unit: unit, grams: grams, per100: per100, nutrients: nutrients, isEstimated: isEstimated)
        }
        if let recipeID, let grams {
            return NewEntry(id: id, date: date, meal: meal, source: source, content: .recipeGrams(id: recipeID, grams: grams), name: name,
                            amount: grams, unit: "g", grams: grams, per100: per100, nutrients: nutrients, isEstimated: isEstimated)
        }
        // The columns of the diary are not vitamins: the server refuses them there.
        let vitamins = micros?.filter { Nutrient(rawValue: $0.key) == nil }
        return NewEntry(id: id, date: date, meal: meal, source: source, content: .quick(grams: grams), name: TextNormalizer.clean(name, max: 120),
                        amount: grams ?? 1, unit: grams != nil ? "g" : "serving", grams: grams, per100: nil, nutrients: nutrients,
                        isEstimated: isEstimated, micros: vitamins?.isEmpty == false ? vitamins : nil)
    }

    /// The entry as the diary shows it before the server has answered.
    public var entry: DiaryEntry {
        var food: String?, recipe: String?
        switch content {
        case .food(let id, _): food = id
        case .recipeServings(let id, _), .recipeGrams(let id, _): recipe = id
        case .quick: break
        }
        return DiaryEntry(id: id, date: date, meal: meal, name: name, amount: amount, unit: unit, grams: grams, foodID: food, recipeID: recipe,
                          nutrients: nutrients, source: source, isEstimated: isEstimated, note: note, photoID: photoID, micros: micros)
    }
    var foodID: String? { if case .food(let id, _) = content { id } else { nil } }

    /// One entry as POST /diary/entries takes it.
    var body: JSONValue {
        var item: [String: JSONValue] = ["id": .string(id)]
        switch content {
        case .food(let food, let grams): item["food_id"] = .string(food); item["grams"] = .number(grams)
        case .recipeServings(let recipe, let n): item["recipe_id"] = .string(recipe); item["servings"] = .number(n)
        case .recipeGrams(let recipe, let grams): item["recipe_id"] = .string(recipe); item["grams"] = .number(grams)
        case .quick(let grams):
            item["name"] = .string(name)
            if let grams { item["grams"] = .number(grams) }
            for n in [Nutrient.kcal, .protein, .fat, .carbs, .fiber] { item[n.rawValue] = .optional(nutrients[n]) }
            // Known only for an entry logged again; a server before 0.6 leaves them out.
            for n in [Nutrient.saturatedFat, .sugars, .salt] { if let v = nutrients[n] { item[n.rawValue] = .number(v) } }
            if let micros { item["micros"] = .object(micros.mapValues(JSONValue.number)) }
            item["estimated"] = .bool(isEstimated)
        }
        if let note, !note.isEmpty { item["note"] = .string(String(note.prefix(500))) }
        if let photoID { item["photo_id"] = .string(photoID) }
        return .object(["items": .array([.object(item)]), "date": .string(date.description), "meal": .string(meal.rawValue),
                        "source": .string(source.rawValue)])
    }

    /// Takes an edit into an entry that has never been sent. nil when the request for a new entry cannot express the edit.
    func absorbing(_ c: EntryChange) -> NewEntry? {
        if c.name != nil, per100 != nil { return nil } // the server names an entry after its food or recipe
        if c.setsNutrients, per100 != nil { return nil }
        var e = self
        if let g = c.grams {
            let changed = c.applied(to: entry)
            switch content {
            case .food(let food, _): e.content = .food(id: food, grams: g)
            case .recipeServings(let recipe, _), .recipeGrams(let recipe, _): e.content = .recipeGrams(id: recipe, grams: g)
            case .quick(let old):
                guard old != nil else { return nil }
                e.content = .quick(grams: g)
            }
            if let old = grams, old > 0 { e.micros = micros?.mapValues { $0 * g / old } }
            e.grams = g; e.amount = g; e.unit = changed.unit
            e.nutrients = per100.map { NutritionMath.scale($0, quantity: g) } ?? changed.nutrients
        }
        if let v = c.kcal { e.nutrients.kcal = v }
        e.nutrients.protein = c.protein.apply(to: e.nutrients.protein)
        e.nutrients.fat = c.fat.apply(to: e.nutrients.fat)
        e.nutrients.carbs = c.carbs.apply(to: e.nutrients.carbs)
        if let v = c.name { e.name = v }
        if let v = c.meal { e.meal = v }
        if let v = c.date { e.date = v }
        e.note = c.note.apply(to: e.note)
        e.photoID = c.photoID.apply(to: e.photoID)
        return e
    }

    func replacing(foodID old: String, with new: String) -> NewEntry {
        guard case .food(old, let g) = content else { return self }
        var e = self
        e.content = .food(id: new, grams: g)
        return e
    }
    func withID(_ new: String) -> NewEntry {
        NewEntry(id: new, date: date, meal: meal, source: source, content: content, name: name, amount: amount, unit: unit, grams: grams,
                 per100: per100, nutrients: nutrients, isEstimated: isEstimated, note: note, photoID: photoID, micros: micros)
    }
}

/// An edit of an entry. Calories and macros can be set only where the entry has no weight; otherwise they follow the grams.
public struct EntryChange: Codable, Hashable, Sendable {
    public var grams: Double?
    public var meal: Meal?
    /// Moves the entry to another day.
    public var date: DiaryDate?
    public var name: String?
    public var kcal: Double?
    public var protein: FieldChange<Double>
    public var fat: FieldChange<Double>
    public var carbs: FieldChange<Double>
    public var note: FieldChange<String>
    public var photoID: FieldChange<String>

    public init(grams: Double? = nil, meal: Meal? = nil, date: DiaryDate? = nil, name: String? = nil, kcal: Double? = nil,
                protein: FieldChange<Double> = .keep, fat: FieldChange<Double> = .keep, carbs: FieldChange<Double> = .keep,
                note: FieldChange<String> = .keep, photoID: FieldChange<String> = .keep) {
        self.grams = grams; self.meal = meal; self.date = date; self.name = name; self.kcal = kcal
        self.protein = protein; self.fat = fat; self.carbs = carbs; self.note = note; self.photoID = photoID
    }

    var setsNutrients: Bool { kcal != nil || !protein.isKept || !fat.isKept || !carbs.isKept }
    public var isEmpty: Bool { self == EntryChange() }

    /// The entry after the edit, by the server's rules.
    public func applied(to entry: DiaryEntry) -> DiaryEntry {
        var e = entry
        if let v = meal { e.meal = v }
        if let v = date { e.date = v }
        if let v = name { e.name = v }
        e.note = note.apply(to: e.note)
        e.photoID = photoID.apply(to: e.photoID)
        if let g = grams, let old = entry.grams, old > 0 {
            // The API does not send the per-100 values of an entry, so the shown ones keep their proportions until the server answers.
            let fromCatalogue = entry.foodID != nil || entry.recipeID != nil
            e.nutrients = entry.nutrients.mapKnown { n, v in
                n == .kcal && fromCatalogue ? NutritionMath.round(v * (g / old)) : NutritionMath.round(v * (g / old), digits: 1)
            }
            e.micros = entry.micros(weighing: g)
            e.grams = g
            e.amount = g
            e.unit = entry.unit == "ml" ? "ml" : "g"
        }
        if let v = kcal { e.nutrients.kcal = v }
        e.nutrients.protein = protein.apply(to: e.nutrients.protein)
        e.nutrients.fat = fat.apply(to: e.nutrients.fat)
        e.nutrients.carbs = carbs.apply(to: e.nutrients.carbs)
        return e
    }

    /// Two edits as one; nil when one request would give another result (first new calories, then a new weight).
    func merged(with later: EntryChange) -> EntryChange? {
        if later.grams != nil, setsNutrients { return nil }
        return EntryChange(grams: later.grams ?? grams, meal: later.meal ?? meal, date: later.date ?? date, name: later.name ?? name,
                           kcal: later.kcal ?? kcal, protein: protein.merged(with: later.protein), fat: fat.merged(with: later.fat),
                           carbs: carbs.merged(with: later.carbs), note: note.merged(with: later.note),
                           photoID: photoID.merged(with: later.photoID))
    }

    var body: JSONValue {
        var o: [String: JSONValue] = [:]
        if let v = grams { o["grams"] = .number(v) }
        if let v = meal { o["meal"] = .string(v.rawValue) }
        if let v = date { o["date"] = .string(v.description) }
        if let v = name { o["name"] = .string(TextNormalizer.clean(v, max: 120)) }
        if let v = kcal { o["kcal"] = .number(v) }
        protein.put("protein_g", into: &o) { .number($0) }
        fat.put("fat_g", into: &o) { .number($0) }
        carbs.put("carbs_g", into: &o) { .number($0) }
        note.put("note", into: &o) { .string(String($0.prefix(500))) }
        photoID.put("photo_id", into: &o) { .string($0) }
        return .object(o)
    }
}
