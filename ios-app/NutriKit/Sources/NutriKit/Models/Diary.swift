import Foundation

/// Where an entry came from.
public struct EntrySource: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let search = EntrySource(rawValue: "search")
    public static let barcode = EntrySource(rawValue: "barcode")
    public static let aiPhoto = EntrySource(rawValue: "ai_photo")
    public static let aiLabel = EntrySource(rawValue: "ai_label")
    public static let aiText = EntrySource(rawValue: "ai_text")
    public static let manual = EntrySource(rawValue: "manual")
    public static let recipe = EntrySource(rawValue: "recipe")
    /// Written by the server only: copied from another day, logged through an AI connection.
    public static let copy = EntrySource(rawValue: "copy")
    public static let mcp = EntrySource(rawValue: "mcp")
}

public struct DiaryEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var date: DiaryDate
    public var meal: Meal
    public var name: String
    public var amount: Double
    /// "g", "ml", "serving" or the name of a portion.
    public var unit: String
    /// The weight in g (ml for drinks); nil for quick calories without a weight.
    public var grams: Double?
    public var foodID: String?
    public var recipeID: String?
    /// For the amount eaten, not per 100.
    public var nutrients: Nutrients
    public var source: EntrySource
    public var isEstimated: Bool
    public var note: String?
    public var photoID: String?
    /// The name of the AI connection that logged the entry; nil: the person did (or the server is older than this field).
    public var loggedBy: String?
    /// When it was written down, which is not when it was eaten. nil until the server has it.
    public var createdAt: Date?
    /// Where the numbers come from. nil: not known, or the server has not seen the entry yet.
    public var dataSource: DataSource?
    /// The food does not say its vitamins, they were read from these foods of the laboratory tables. Empty: nothing is borrowed.
    public var similar: [SimilarFood]
    /// Vitamins, minerals and the rest for the amount eaten, by the codes of `NutrientCatalogue`. nil: nobody knows them, or the day came
    /// without them.
    public var micros: [String: Double]?
    /// A dish (server 0.10): its parts in their order, at the weight of the entry. Empty: any other entry, or a server older than dishes.
    /// `isEstimated` of a dish says that some part is an AI's estimate; `isWholeGuess` whether all are.
    public var components: [DishPart]
    /// Some part of the dish is an AI's estimate. false for any other entry.
    public var partsEstimated: Bool
    /// What only some parts of a dish know, for the whole portion: there is at least `value` ("≥"). nil: nothing such, or the day came without
    /// vitamins.
    public var microsPartial: [String: PartialAmount]?

    public init(id: String, date: DiaryDate, meal: Meal, name: String, amount: Double, unit: String, grams: Double?, foodID: String? = nil,
                recipeID: String? = nil, nutrients: Nutrients, source: EntrySource = .manual, isEstimated: Bool = false, note: String? = nil,
                photoID: String? = nil, loggedBy: String? = nil, createdAt: Date? = nil, dataSource: DataSource? = nil,
                similar: [SimilarFood] = [], micros: [String: Double]? = nil, components: [DishPart] = [], microsPartial: [String: PartialAmount]? = nil) {
        self.dataSource = dataSource; self.similar = similar; self.micros = micros
        self.id = id; self.date = date; self.meal = meal; self.name = name; self.amount = amount; self.unit = unit; self.grams = grams
        self.foodID = foodID; self.recipeID = recipeID; self.nutrients = nutrients; self.source = source; self.isEstimated = isEstimated
        self.note = note; self.photoID = photoID; self.loggedBy = loggedBy; self.createdAt = createdAt
        self.components = components; partsEstimated = components.contains(where: \.isEstimated); self.microsPartial = microsPartial
    }

    /// The vitamins of another weight of the same food.
    func micros(weighing new: Double?) -> [String: Double]? {
        guard let new, let grams, grams > 0, new != grams else { return micros }
        return micros?.mapValues { $0 * (new / grams) }
    }

    /// With a weight the person edits the grams and the nutrients follow; without one, the calories themselves.
    public var isEditedByWeight: Bool { grams != nil }

    enum CodingKeys: String, CodingKey {
        case id, date, meal, name, amount, unit, grams, foodID = "food_id", recipeID = "recipe_id", source, isEstimated = "estimated", note
        case photoID = "photo_id", loggedBy = "logged_by", createdAt = "created_at", dataSource = "data_source", similar, micros
        case components, partsEstimated = "parts_estimated", microsPartial = "micros_partial"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        date = try c.decode(DiaryDate.self, forKey: .date)
        meal = c.maybe(.meal) ?? .snack
        name = c.text(.name) ?? ""
        let weight = c.number(.grams)
        grams = weight
        amount = c.number(.amount) ?? weight ?? 1
        unit = c.text(.unit) ?? (weight == nil ? "serving" : "g")
        foodID = c.text(.foodID)
        recipeID = c.text(.recipeID)
        nutrients = try Nutrients(from: decoder)
        source = c.maybe(.source) ?? .manual
        isEstimated = c.flag(.isEstimated) ?? false
        note = c.text(.note)
        photoID = c.text(.photoID)
        loggedBy = c.text(.loggedBy)
        createdAt = c.moment(.createdAt)
        dataSource = c.maybe(.dataSource)
        similar = c.list(.similar)
        micros = c.amounts(.micros)
        // null, missing (an older server, a file saved before dishes) or empty: an ordinary entry.
        components = c.list(.components)
        partsEstimated = !components.isEmpty && (c.flag(.partsEstimated) ?? components.contains(where: \.isEstimated))
        microsPartial = c.byCode(.microsPartial)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(date, forKey: .date)
        try c.encode(meal, forKey: .meal)
        try c.encode(name, forKey: .name)
        try c.encode(amount, forKey: .amount)
        try c.encode(unit, forKey: .unit)
        try c.encodeIfPresent(grams, forKey: .grams)
        try c.encodeIfPresent(foodID, forKey: .foodID)
        try c.encodeIfPresent(recipeID, forKey: .recipeID)
        try c.encode(source, forKey: .source)
        try c.encode(isEstimated, forKey: .isEstimated)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(photoID, forKey: .photoID)
        try c.encodeIfPresent(loggedBy, forKey: .loggedBy)
        try c.encodeMoment(createdAt, .createdAt)
        try c.encodeIfPresent(dataSource, forKey: .dataSource)
        if !similar.isEmpty { try c.encode(similar, forKey: .similar) }
        try c.encodeIfPresent(micros, forKey: .micros)
        if isDish {
            try c.encode(components, forKey: .components)
            try c.encode(partsEstimated, forKey: .partsEstimated)
        }
        try c.encodeIfPresent(microsPartial, forKey: .microsPartial)
        try nutrients.encode(to: encoder)
    }
}

/// Activity of a day. Shown next to the day, never added to what is left.
public struct Exercise: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var minutes: Double?
    public var kcal: Double?
    /// "manual" or where it was imported from.
    public var source: String

    public init(id: String, title: String, minutes: Double? = nil, kcal: Double?, source: String = "manual") {
        self.id = id; self.title = title; self.minutes = minutes; self.kcal = kcal; self.source = source
    }
    enum CodingKeys: String, CodingKey { case id, title, minutes = "duration_min", kcal, source }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        title = c.text(.title) ?? ""
        minutes = c.number(.minutes)
        kcal = c.number(.kcal)
        source = c.text(.source) ?? "manual"
    }
}

/// "Count activity" (server 0.9.2): whether what the phone says was burned is added to each day's calorie target. It goes with the targets:
/// switching it on lowers the saved target to that of a sedentary person (`DiaryStore.setActivityMode`).
public enum ActivityMode: String, Codable, Hashable, Sendable, CaseIterable {
    case off, half, full
    /// The part of what is burned that is added to the target.
    public var share: Double {
        switch self {
        case .off: 0
        case .half: 0.5
        case .full: 1
        }
    }
}

/// Daily targets. nil: not set.
public struct Goals: Codable, Hashable, Sendable {
    public var kcal: Double?
    public var protein: Double?
    public var fat: Double?
    public var carbs: Double?
    public var fiber: Double?
    /// The first day these targets count from.
    public var validFrom: DiaryDate?
    /// Never sent with the targets: it is switched on its own, and new targets keep it.
    public var activity: ActivityMode

    public init(kcal: Double?, protein: Double? = nil, fat: Double? = nil, carbs: Double? = nil, fiber: Double? = nil,
                validFrom: DiaryDate? = nil, activity: ActivityMode = .off) {
        self.kcal = kcal; self.protein = protein; self.fat = fat; self.carbs = carbs; self.fiber = fiber; self.validFrom = validFrom
        self.activity = activity
    }
    enum CodingKeys: String, CodingKey {
        case kcal, protein = "protein_g", fat = "fat_g", carbs = "carbs_g", fiber = "fiber_g", validFrom = "valid_from", activity
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kcal: c.number(.kcal), protein: c.number(.protein), fat: c.number(.fat), carbs: c.number(.carbs), fiber: c.number(.fiber),
                  validFrom: c.maybe(.validFrom), activity: c.maybe(.activity) ?? .off)
    }

    /// The server accepts a target of 1000 to 8000 kcal.
    public var canSave: Bool { kcal.map { (1000...8000).contains($0) } ?? false }
    /// Under 1200 kcal a day: the app has to say that this is very low and that it is self-tracking, not medical advice.
    public var isVeryLow: Bool { kcal.map { $0 < 1200 } ?? false }

    public subscript(_ n: Nutrient) -> Double? {
        switch n {
        case .kcal: kcal
        case .protein: protein
        case .fat: fat
        case .carbs: carbs
        case .fiber: fiber
        default: nil
        }
    }
    var body: JSONValue {
        .object(["kcal": .optional(kcal), "protein_g": .optional(protein), "fat_g": .optional(fat), "carbs_g": .optional(carbs),
                 "fiber_g": .optional(fiber)])
    }
}

/// A day whose target counts activity. Its `goals.kcal` is the target of that day: the saved one, `targetKcal`, with `addedKcal` in it.
public struct DayActivity: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Hashable, Sendable {
        case appleHealth = "apple_health", healthConnect = "health_connect"
        /// Workouts logged by hand: they count while the phone has sent nothing for the day.
        case exercises
    }
    /// `.half` or `.full`.
    public var counted: ActivityMode
    /// nil: nothing known about the day yet.
    public var burnedKcal: Double?
    public var source: Source?
    public var addedKcal: Double
    /// The saved target, without what was burned. Forms for the targets show this one.
    public var targetKcal: Double

    public init(counted: ActivityMode, burnedKcal: Double? = nil, source: Source? = nil, targetKcal: Double) {
        self.counted = counted; self.burnedKcal = burnedKcal.map { $0.rounded() }; self.source = source; self.targetKcal = targetKcal
        addedKcal = ((burnedKcal ?? 0) * counted.share).rounded()
    }
    enum CodingKeys: String, CodingKey {
        case counted, burnedKcal = "burned_kcal", source, addedKcal = "added_kcal", targetKcal = "target_kcal"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        counted = c.maybe(.counted) ?? .full
        burnedKcal = c.number(.burnedKcal)
        source = c.maybe(.source)
        addedKcal = c.number(.addedKcal) ?? 0
        targetKcal = try c.decode(Double.self, forKey: .targetKcal)
    }
}

/// One day of the diary as the server sends it, or as the phone works it out offline by the same rules.
public struct DiaryDay: Codable, Hashable, Sendable {
    public var date: DiaryDate
    /// Today in the profile's time zone at the moment of the answer.
    public var today: DiaryDate
    /// "HH:mm" in the profile's time zone at the moment of the answer.
    public var localTime: String?
    public var timeZoneID: String?
    public var entries: [DiaryEntry]
    /// nil: no entry of the day knows the nutrient. Listed in `incomplete`: only the entries that know it are counted,
    /// so the real amount is higher.
    public var totals: Nutrients
    public var incomplete: [Nutrient]
    /// 0 for a meal without entries; no value when no entry of the meal knows its calories.
    public var mealCalories: [Meal: Double]
    public var goals: Goals?
    /// What is left of the targets (kcal, protein, fat, carbs). Burned calories are in it only through `activity`.
    public var remaining: Nutrients?
    public var exercises: [Exercise]
    public var burnedCalories: Double
    /// nil: the day's target does not count activity.
    public var activity: DayActivity?
    /// Every nutrient of the day by its code, worked out by the server. nil: an older server, or it has never been asked about this day.
    /// Changes made on the phone are not in it until the day is read again.
    public var nutrients: [String: NutrientSum]?
    public var norms: [String: NutrientNorm]?
    /// The server is looking up the vitamins of something on this day right now: ask again in some seconds. Not kept on the disk.
    public var nutrientsComing = false

    public init(date: DiaryDate, today: DiaryDate, localTime: String? = nil, timeZoneID: String? = nil, entries: [DiaryEntry] = [],
                goals: Goals? = nil, exercises: [Exercise] = []) {
        self.date = date; self.today = today; self.localTime = localTime; self.timeZoneID = timeZoneID; self.entries = entries
        self.goals = goals; self.exercises = exercises
        totals = Nutrients(); incomplete = []; mealCalories = [:]; remaining = nil; burnedCalories = 0
        if let goals { setGoals(goals) } else { recalculate() }
    }

    /// The saved targets of the day, without what activity adds: what a form for the targets shows and what is saved again.
    public var savedGoals: Goals? {
        guard var g = goals else { return nil }
        if let activity { g.kcal = activity.targetKcal }
        return g
    }
    /// New saved targets for the day, as the server would give them: what was burned stays known and is added again when they count it.
    public mutating func setGoals(_ saved: Goals) {
        var g = saved
        if saved.activity != .off, let kcal = saved.kcal {
            let a = DayActivity(counted: saved.activity, burnedKcal: activity?.burnedKcal ?? burnedByHand, source: activity?.source ?? (burnedByHand == nil ? nil : .exercises),
                                targetKcal: kcal)
            g.kcal = kcal + a.addedKcal
            activity = a
        } else {
            activity = nil
        }
        goals = g
        recalculate()
    }
    /// What the phone counted for the day. It takes the place of workouts logged by hand. Nothing changes when the target does not count it.
    public mutating func takeBurned(_ kcal: Double, from source: DayActivity.Source) {
        guard let a = activity, var g = goals else { return }
        let new = DayActivity(counted: a.counted, burnedKcal: kcal, source: source, targetKcal: a.targetKcal)
        g.kcal = new.targetKcal + new.addedKcal
        activity = new
        goals = g
        recalculate()
    }
    /// Workouts logged by hand that know their calories; nil when none does.
    private var burnedByHand: Double? {
        let known = exercises.compactMap(\.kcal)
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    public func entries(of meal: Meal) -> [DiaryEntry] { entries.filter { $0.meal == meal } }
    public func isIncomplete(_ n: Nutrient) -> Bool { incomplete.contains(n) }
    /// Worth a note on the screen: calories or a macro are known only in part, so the totals are too low.
    public var hasUnknownMainNutrients: Bool { incomplete.contains { Nutrient.main.contains($0) } }

    /// Totals, the meals and what is left from the entries, by the server's rules.
    mutating func recalculate() {
        let s = NutritionMath.sum(entries.map(\.nutrients))
        totals = s.totals
        incomplete = s.incomplete
        mealCalories = [:]
        for m in Meal.allCases { mealCalories[m] = NutritionMath.sum(entries(of: m).map(\.nutrients)).totals.kcal }
        remaining = NutritionMath.remaining(goals: goals, totals: totals)
        burnedCalories = NutritionMath.round(exercises.reduce(0) { $0 + ($1.kcal ?? 0) })
    }

    /// The answer to a change comes without vitamins: those of the day as it was stay, so that they do not flicker, until it is read again.
    func keepingNutrients(of old: DiaryDay) -> DiaryDay {
        guard nutrients == nil, let sums = old.nutrients else { return self }
        var d = self
        d.nutrients = sums
        d.norms = old.norms
        d.nutrientsComing = old.nutrientsComing
        let before = Dictionary(old.entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in d.entries.indices where d.entries[i].micros == nil && d.entries[i].microsPartial == nil {
            guard let e = before[d.entries[i].id], e.foodID == d.entries[i].foodID, e.name == d.entries[i].name else { continue }
            d.entries[i].takeVitamins(of: e)
        }
        return d
    }

    enum CodingKeys: String, CodingKey {
        case date, today, localTime = "local_time", timeZoneID = "timezone", entries, totals, incomplete, mealCalories = "meals_kcal"
        case goals, remaining, exercises, burnedCalories = "burned_kcal", activity, nutrients, norms, nutrientsComing = "nutrients_coming"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(DiaryDate.self, forKey: .date)
        today = c.maybe(.today) ?? date
        localTime = c.text(.localTime)
        timeZoneID = c.text(.timeZoneID)
        entries = try c.requiredList(.entries)
        totals = try c.decode(Nutrients.self, forKey: .totals)
        incomplete = c.list(.incomplete, String.self).compactMap(Nutrient.init(rawValue:))
        goals = c.maybe(.goals)
        remaining = c.maybe(.remaining)
        exercises = c.list(.exercises)
        burnedCalories = c.number(.burnedCalories) ?? 0
        activity = c.maybe(.activity)
        nutrients = c.byCode(.nutrients)
        norms = c.byCode(.norms)
        nutrientsComing = c.flag(.nutrientsComing) ?? false
        mealCalories = [:]
        if let m = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: .mealCalories) {
            for meal in Meal.allCases { mealCalories[meal] = m.number(AnyKey(meal.rawValue)) }
        }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(date, forKey: .date)
        try c.encode(today, forKey: .today)
        try c.encodeIfPresent(localTime, forKey: .localTime)
        try c.encodeIfPresent(timeZoneID, forKey: .timeZoneID)
        try c.encode(entries, forKey: .entries)
        try c.encode(totals, forKey: .totals)
        try c.encode(incomplete, forKey: .incomplete)
        try c.encodeIfPresent(goals, forKey: .goals)
        try c.encodeIfPresent(remaining, forKey: .remaining)
        try c.encode(exercises, forKey: .exercises)
        try c.encode(burnedCalories, forKey: .burnedCalories)
        try c.encodeIfPresent(activity, forKey: .activity)
        try c.encodeIfPresent(nutrients, forKey: .nutrients)
        try c.encodeIfPresent(norms, forKey: .norms)
        var m = c.nestedContainer(keyedBy: AnyKey.self, forKey: .mealCalories)
        for (meal, v) in mealCalories { try m.encode(v, forKey: AnyKey(meal.rawValue)) }
    }
}
