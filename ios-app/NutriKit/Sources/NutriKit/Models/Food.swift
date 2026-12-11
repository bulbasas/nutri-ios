import Foundation

/// What "100" means for a food: 100 g or 100 ml.
public enum FoodBasis: String, Codable, Sendable, Hashable, CaseIterable {
    case g, ml
    public init(from decoder: Decoder) throws {
        self = FoodBasis(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .g
    }
}

public struct FoodSource: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let user = FoodSource(rawValue: "user")
    /// Open Food Facts (ODbL): show `Food.attribution`.
    public static let openFoodFacts = FoodSource(rawValue: "off")
    public static let usda = FoodSource(rawValue: "usda")
}

public struct Food: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// In the profile's language when the server has it, with the brand in brackets.
    public var name: String
    public var source: FoodSource
    /// The person's own food: it can be edited and deleted.
    public var isMine: Bool
    public var barcode: String?
    public var basis: FoodBasis
    public var per100: Nutrients
    public var portions: [FoodPortion]
    public var isEstimated: Bool
    /// Where the data comes from; the licence asks to show it. nil for own foods.
    public var attribution: String?
    /// Only in the list of recent foods: how often it was logged and the last amount.
    public var timesLogged: Int?
    public var lastGrams: Double?
    /// The food does not say its vitamins, they were read from these foods of the laboratory tables. Empty: nothing is borrowed.
    public var similar: [SimilarFood]

    public init(id: String, name: String, source: FoodSource = .user, isMine: Bool = true, barcode: String? = nil, basis: FoodBasis = .g,
                per100: Nutrients, portions: [FoodPortion] = [], isEstimated: Bool = false, attribution: String? = nil,
                timesLogged: Int? = nil, lastGrams: Double? = nil, similar: [SimilarFood] = []) {
        self.id = id; self.name = name; self.source = source; self.isMine = isMine; self.barcode = barcode; self.basis = basis
        self.per100 = per100; self.portions = portions; self.isEstimated = isEstimated; self.attribution = attribution
        self.timesLogged = timesLogged; self.lastGrams = lastGrams; self.similar = similar
    }

    enum CodingKeys: String, CodingKey {
        case id, name, source, isMine = "mine", barcode, basis, per100, portions, isEstimated = "estimated", attribution
        case timesLogged = "times", lastGrams = "last_grams", similar
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        name = c.text(.name) ?? ""
        source = c.maybe(.source) ?? FoodSource(rawValue: "")
        isMine = c.flag(.isMine) ?? (source == .user)
        barcode = c.text(.barcode)
        basis = c.maybe(.basis) ?? .g
        per100 = c.maybe(.per100) ?? Nutrients()
        portions = c.list(.portions)
        isEstimated = c.flag(.isEstimated) ?? false
        attribution = c.text(.attribution)
        timesLogged = c.int(.timesLogged)
        lastGrams = c.number(.lastGrams)
        similar = c.list(.similar)
    }
}

/// A food to create or change: the own-food form, a scanned label, the AI's reading of a label. Values are per 100 g or 100 ml.
public struct FoodDraft: Codable, Hashable, Sendable {
    public var name: String
    public var brand: String?
    public var barcode: String?
    public var basis: FoodBasis
    public var per100: Nutrients
    public var portions: [FoodPortion]
    public var isEstimated: Bool

    public init(name: String = "", brand: String? = nil, barcode: String? = nil, basis: FoodBasis = .g, per100: Nutrients = Nutrients(),
                portions: [FoodPortion] = [], isEstimated: Bool = false) {
        self.name = name; self.brand = brand; self.barcode = barcode; self.basis = basis
        self.per100 = per100; self.portions = portions; self.isEstimated = isEstimated
    }

    /// The form can be saved: the name and the calories are known, as in the web app.
    public var canSave: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && per100.kcal != nil }
    /// Label arithmetic, checked on the phone without a request. The person decides what to do about it.
    public var warnings: [LabelWarning] { LabelWarning.check(per100) }

    enum CodingKeys: String, CodingKey { case name, brand, barcode, basis, portions, isEstimated = "estimated" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: c.text(.name) ?? "", brand: c.text(.brand), barcode: c.text(.barcode), basis: c.maybe(.basis) ?? .g,
                  per100: try Nutrients(from: decoder), portions: c.list(.portions), isEstimated: c.flag(.isEstimated) ?? false)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(brand, forKey: .brand)
        try c.encodeIfPresent(barcode, forKey: .barcode)
        try c.encode(basis, forKey: .basis)
        try c.encode(portions, forKey: .portions)
        try c.encode(isEstimated, forKey: .isEstimated)
        try per100.encode(to: encoder)
    }

    /// The request body. Unknown values go as null: a food being edited must lose a value the person has cleared.
    func body(id: String? = nil) -> JSONValue {
        let brand = brand.map { TextNormalizer.clean($0, max: 60) }.flatMap { $0.isEmpty ? nil : $0 }
        var o: [String: JSONValue] = [
            "name": .string(TextNormalizer.clean(name, max: 120)), "brand": .optional(brand),
            "barcode": .optional(Barcode.normalized(barcode)), "basis": .string(basis.rawValue), "estimated": .bool(isEstimated),
            "portions": .array(portions.filter { $0.grams > 0 && !$0.name.isEmpty }.prefix(6).map {
                .object(["name": .string(TextNormalizer.clean($0.name, max: 60)), "g": .number($0.grams)])
            }),
        ]
        for n in Nutrient.allCases { o[n.rawValue] = .optional(per100[n]) }
        if let id { o["id"] = .string(id) }
        return .object(o)
    }

    /// The food as it looks in the lists before the server has answered.
    func food(id: String) -> Food {
        let b = TextNormalizer.clean(brand ?? "", max: 40)
        return Food(id: id, name: TextNormalizer.clean(name, max: 120) + (b.isEmpty ? "" : " (\(b))"), barcode: Barcode.normalized(barcode),
                    basis: basis, per100: per100, portions: portions, isEstimated: isEstimated)
    }
}

public enum Barcode {
    /// The 8-14 digits the server accepts, or nil. Spaces and dashes are dropped.
    public static func normalized(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let s = raw.filter { !$0.isWhitespace && $0 != "-" }
        return (8...14).contains(s.count) && s.allSatisfy { $0.isASCII && $0.isNumber } ? s : nil
    }
    /// The last digit of EAN-8, UPC-A, EAN-13 and GTIN-14 proves the others: false for a misread or mistyped code.
    public static func hasValidCheckDigit(_ code: String) -> Bool {
        let d = code.compactMap(\.wholeNumberValue)
        guard d.count == code.count, [8, 12, 13, 14].contains(d.count) else { return false }
        let sum = d.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        return (10 - sum % 10) % 10 == d[d.count - 1]
    }
    /// One key for the same product: a scanner may read UPC-A as EAN-13 with a zero in front.
    static func key(_ code: String) -> String {
        let s = String(code.drop { $0 == "0" })
        return s.isEmpty ? code : s
    }
}
