import Foundation

// A dish (server 0.10): one diary entry made of parts that an AI client named. The server sums them; the phone only shows them, follows a
// weight that is being typed, and logs the same dish again. The rules are those of the site.

/// One part of a dish in the amount it has at the weight of the entry: a food of the catalogue, or a name with numbers of its own (an AI's
/// estimate).
public struct DishPart: Codable, Hashable, Sendable {
    /// nil: not a food of the catalogue.
    public var foodID: String?
    public var name: String
    public var grams: Double
    /// For `grams`, not per 100. Unknown ones are nil, never 0.
    public var nutrients: Nutrients
    /// An AI's estimate.
    public var isEstimated: Bool
    /// The part does not say its vitamins: they were read from these foods of the laboratory tables.
    public var similar: [SimilarFood]
    /// For `grams`. nil: the day came without vitamins (only `?nutrients=1` has them, an answer to a change has none).
    public var micros: [String: Double]?

    public init(foodID: String? = nil, name: String, grams: Double, nutrients: Nutrients, isEstimated: Bool = false, similar: [SimilarFood] = [],
                micros: [String: Double]? = nil) {
        self.foodID = foodID; self.name = name; self.grams = grams; self.nutrients = nutrients; self.isEstimated = isEstimated
        self.similar = similar; self.micros = micros
    }

    /// `k` times as much: the grams, every known nutrient and the vitamins. Not rounded, so that going back to the old weight gives the same
    /// numbers; the screens round what they show.
    public func scaled(_ k: Double) -> DishPart {
        guard k != 1, k.isFinite, k >= 0 else { return self }
        var p = self
        p.grams = grams * k
        p.nutrients = nutrients.mapKnown { _, v in v * k }
        p.micros = micros?.mapValues { $0 * k }
        return p
    }

    /// It knows some vitamins or minerals (those of similar foods too).
    public var hasMicros: Bool { !(micros ?? [:]).isEmpty }

    enum CodingKeys: String, CodingKey { case foodID = "food_id", name, grams, isEstimated = "estimated", similar, micros }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        foodID = c.text(.foodID)
        name = c.text(.name) ?? ""
        grams = max(0, c.number(.grams) ?? 0)
        nutrients = try Nutrients(from: decoder)
        isEstimated = c.flag(.isEstimated) ?? false
        similar = c.list(.similar)
        micros = c.amounts(.micros)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(foodID, forKey: .foodID)
        try c.encode(name, forKey: .name)
        try c.encode(grams, forKey: .grams)
        try c.encode(isEstimated, forKey: .isEstimated)
        if !similar.isEmpty { try c.encode(similar, forKey: .similar) }
        try c.encodeIfPresent(micros, forKey: .micros)
        try nutrients.encode(to: encoder)
    }

    /// One part as POST /diary/entries takes it, at the amount it has: a food by its id, anything else with its numbers. Vitamins of similar
    /// foods are not its own, so they are not sent as such; the columns of the diary are not vitamins either.
    var body: JSONValue {
        let g = Self.tenth(grams)
        if let foodID { return .object(["food_id": .string(foodID), "grams": .number(g)]) }
        var o: [String: JSONValue] = ["name": .string(TextNormalizer.clean(name, max: 120)), "grams": .number(g), "estimated": .bool(isEstimated)]
        for n in Nutrient.allCases { o[n.rawValue] = .optional(nutrients[n]) }
        if similar.isEmpty, let own = micros?.filter({ Nutrient(rawValue: $0.key) == nil && $0.value.isFinite }), !own.isEmpty {
            o["micros"] = .object(own.mapValues(JSONValue.number))
        }
        return .object(o)
    }
    /// A tenth of a gram, at least one: as the site sends them.
    static func tenth(_ g: Double) -> Double { max(0.1, (g * 10).rounded() / 10) }
}

extension DiaryEntry {
    /// A dish has its parts. An older server sends none, and an entry without them is an ordinary one.
    public var isDish: Bool { !components.isEmpty }
    /// An AI's estimate as a whole: an ordinary entry marked so, or a dish all of whose parts are estimates. A dish with one estimated sauce is
    /// not: its `isEstimated` only says that some part is.
    public var isWholeGuess: Bool { isDish ? components.allSatisfy(\.isEstimated) : isEstimated }

    /// The parts at another weight of the whole dish, in the same proportion: what the server will say after saving, shown while the weight is
    /// typed. Nothing typed, or no number: the parts as they are.
    public func parts(weighing new: Double?) -> [DishPart] {
        guard let new, new >= 0, let grams, grams > 0, new != grams else { return components }
        return components.map { $0.scaled(new / grams) }
    }

    /// How much of a nutrient the entry has, for "which food it came from". A dish may know it only for some parts: then it has at least so
    /// much. nil: none, or nothing known.
    public func amount(of code: String) -> NutrientAmount? {
        if let whole = micros?[code], whole > 0 {
            // Of a dish only the parts that bring this nutrient count: one estimated sauce without iron does not make its iron a guess.
            let given = components.filter { $0.micros != nil }
            let isApproximate = given.isEmpty
                ? isEstimated || !similar.isEmpty
                : given.contains { ($0.isEstimated || !$0.similar.isEmpty) && ($0.micros?[code] ?? 0) > 0 }
            return NutrientAmount(value: whole, mark: isApproximate ? .approximate : nil)
        }
        if let part = microsPartial?[code], part.value > 0 { return NutrientAmount(value: part.value, mark: .atLeast) }
        return nil
    }
    /// The vitamins of a dish together with what only some parts know (at least so much). nil: none.
    public var microsWithPartial: [String: Double]? {
        var all = micros ?? [:]
        for (code, p) in microsPartial ?? [:] where p.value > 0 && all[code] == nil { all[code] = p.value }
        return all.isEmpty ? nil : all
    }
    /// The codes that a dish knows only for some parts.
    public var partlyKnown: Set<String> { Set((microsPartial ?? [:]).filter { $0.value.value > 0 }.keys) }

    /// The answer to a change comes without vitamins: those of the same entry as it was are taken, at its new weight. Of a dish also what
    /// only some parts know and the vitamins of each part, while the parts are the same.
    mutating func takeVitamins(of old: DiaryEntry) {
        let k = (grams ?? 0) > 0 && (old.grams ?? 0) > 0 ? grams! / old.grams! : 1
        micros = old.micros(weighing: grams)
        if microsPartial == nil { microsPartial = old.microsPartial?.mapValues { PartialAmount(value: $0.value * k, coverage: $0.coverage) } }
        guard components.count == old.components.count else { return }
        for i in components.indices where components[i].micros == nil && components[i].name == old.components[i].name {
            let was = old.components[i]
            components[i].micros = was.grams > 0 ? was.micros?.mapValues { $0 * components[i].grams / was.grams } : was.micros
        }
    }
}

/// How much of a nutrient one entry has: "≈" when a part of it is an estimate or comes from similar foods, "≥" when a dish knows it only for
/// some parts.
public struct NutrientAmount: Hashable, Sendable {
    public enum Mark: Hashable, Sendable { case approximate, atLeast }
    public let value: Double
    public let mark: Mark?
}
