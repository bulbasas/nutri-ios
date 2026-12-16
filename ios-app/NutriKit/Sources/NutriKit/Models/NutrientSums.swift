import Foundation

// Vitamins, minerals and the rest of the composition (server 0.6.0 and newer). An older server sends none of it: then everything here is nil or empty
// and the screens do without. `Nutrient` is only what the diary has columns for; here a nutrient is the code the server gives it.

/// One nutrient of a day, or its daily average over a period.
public struct NutrientSum: Codable, Hashable, Sendable {
    /// Who knows the value.
    public enum Known: Hashable, Sendable {
        /// A day: entries that know it, of all entries.
        case entries(Int, of: Int)
        /// A period: days that know it at all, those of them where every entry does, all days with entries.
        case days(Int, complete: Int, of: Int)
    }
    /// nil: nobody knows it. Never shown as 0.
    public var value: Double?
    /// 0...1 of the calories come from food that knows it.
    public var coverage: Double
    /// The part of `value` that an AI has estimated.
    public var fromEstimates: Double
    /// The part of `value` that was read from similar foods of the laboratory tables.
    public var fromSimilar: Double
    public var known: Known
    /// Of the norm, in whole per cent. nil: there is no norm, or nothing is known.
    public var percent: Double?

    public init(value: Double?, coverage: Double = 1, fromEstimates: Double = 0, fromSimilar: Double = 0, known: Known, percent: Double? = nil) {
        self.value = value; self.coverage = coverage; self.fromEstimates = fromEstimates; self.fromSimilar = fromSimilar
        self.known = known; self.percent = percent
    }

    /// A part of the food does not know it, so there is at least this much: "≥".
    public var isLowerBound: Bool {
        guard value != nil else { return false }
        return switch known {
        case .entries(let n, let all): n < all
        case .days(let n, let complete, _): complete < n
        }
    }

    enum CodingKeys: String, CodingKey {
        case value, coverage, fromEstimates = "from_estimates", fromSimilar = "from_similar", percent
        case entriesKnown = "entries_known", entriesTotal = "entries_total"
        case daysKnown = "days_known", daysComplete = "days_complete", daysTotal = "days_total"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        value = c.number(.value)
        coverage = min(1, max(0, c.number(.coverage) ?? 0))
        fromEstimates = c.number(.fromEstimates) ?? 0
        fromSimilar = c.number(.fromSimilar) ?? 0
        percent = c.number(.percent)
        if let total = c.int(.entriesTotal) { known = .entries(c.int(.entriesKnown) ?? 0, of: total) }
        else {
            let days = c.int(.daysKnown) ?? 0
            known = .days(days, complete: c.int(.daysComplete) ?? 0, of: c.int(.daysTotal) ?? days)
        }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(value, forKey: .value)
        try c.encode(coverage, forKey: .coverage)
        try c.encode(fromEstimates, forKey: .fromEstimates)
        try c.encode(fromSimilar, forKey: .fromSimilar)
        try c.encodeIfPresent(percent, forKey: .percent)
        switch known {
        case .entries(let n, let all):
            try c.encode(n, forKey: .entriesKnown)
            try c.encode(all, forKey: .entriesTotal)
        case .days(let n, let complete, let all):
            try c.encode(n, forKey: .daysKnown)
            try c.encode(complete, forKey: .daysComplete)
            try c.encode(all, forKey: .daysTotal)
        }
    }
}

/// How much of a nutrient a healthy adult of this sex and age needs in a day. A reference, not advice.
public struct NutrientNorm: Codable, Hashable, Sendable {
    /// nil: there is only a limit.
    public var value: Double?
    /// The tolerable upper intake level.
    public var upperLimit: Double?
    /// More than this is a risk for the heart and the vessels: sodium. Such a nutrient is never "reached".
    public var riskLimit: Double?
    /// The profile has no sex or year of birth: the more cautious norm is used.
    public var isAssumed: Bool

    public init(value: Double?, upperLimit: Double? = nil, riskLimit: Double? = nil, isAssumed: Bool = false) {
        self.value = value; self.upperLimit = upperLimit; self.riskLimit = riskLimit; self.isAssumed = isAssumed
    }
    enum CodingKeys: String, CodingKey { case value, upperLimit = "ul", riskLimit = "cdrr", isAssumed = "assumed" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(value: c.number(.value), upperLimit: c.number(.upperLimit), riskLimit: c.number(.riskLimit), isAssumed: c.flag(.isAssumed) ?? false)
    }
}

/// A food of the laboratory tables whose vitamins stand in for those that a food does not say itself.
public struct SimilarFood: Codable, Hashable, Sendable {
    public var name: String
    /// In 100 g or ml of the food.
    public var grams: Double?

    public init(name: String, grams: Double? = nil) { self.name = name; self.grams = grams }
    enum CodingKeys: String, CodingKey { case name, grams = "g" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.requiredText(.name), grams: c.number(.grams))
    }
}
extension Sequence where Element == SimilarFood {
    /// Every name once, in the order of the server.
    public var names: [String] {
        var seen: Set<String> = []
        return map(\.name).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

/// Where the numbers of an entry come from. (`EntrySource` is how the entry was made.)
public struct DataSource: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let aiEstimate = DataSource(rawValue: "ai_estimate")
    /// Numbers a person has typed in for this entry alone.
    public static let quick = DataSource(rawValue: "quick")
    /// The sum of the parts of a dish (server 0.10).
    public static let dish = DataSource(rawValue: "dish")
}

/// The names, units and groups of all nutrients (GET /nutrients). They change only with the server.
public struct NutrientCatalogue: Codable, Hashable, Sendable {
    public struct Name: Codable, Hashable, Sendable {
        public var en: String, ru: String, lt: String
        public init(en: String, ru: String, lt: String) { self.en = en; self.ru = ru; self.lt = lt }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            en = try c.requiredText(.en)
            ru = c.text(.ru) ?? en
            lt = c.text(.lt) ?? en
        }
        public func callAsFunction(_ language: AppLanguage) -> String {
            switch language { case .en: en; case .ru: ru; case .lt: lt }
        }
        /// In the middle of a sentence: "витамин B6", the rest of the name as it is.
        public func inside(_ language: AppLanguage) -> String {
            let s = self(language)
            return s.prefix(1).lowercased() + s.dropFirst()
        }
    }
    public struct Unit: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let kcal = Unit(rawValue: "kcal")
        public static let grams = Unit(rawValue: "g")
        public static let milligrams = Unit(rawValue: "mg")
        public static let micrograms = Unit(rawValue: "ug")
    }
    public struct Group: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let vitamins = Group(rawValue: "vitamins")
        public static let minerals = Group(rawValue: "minerals")
        public static let carbs = Group(rawValue: "carbs")
        public static let fats = Group(rawValue: "fats")
        public static let protein = Group(rawValue: "protein")
        public static let general = Group(rawValue: "general")
    }
    public struct Item: Codable, Hashable, Sendable, Identifiable {
        /// "vitamin_c_mg": the key of sums, norms and `DiaryEntry.micros`.
        public var code: String
        public var name: Name
        public var unit: Unit
        public var group: Group
        /// A sum of other nutrients of the list ("methionine and cystine").
        public var isCombined: Bool
        public var id: String { code }

        public init(code: String, name: Name, unit: Unit, group: Group, isCombined: Bool = false) {
            self.code = code; self.name = name; self.unit = unit; self.group = group; self.isCombined = isCombined
        }
        enum CodingKeys: String, CodingKey { case code, unit, group, of }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.init(code: try c.requiredText(.code), name: try Name(from: decoder), unit: try c.decode(Unit.self, forKey: .unit),
                      group: try c.decode(Group.self, forKey: .group), isCombined: c.maybe(.of, JSONValue.self) != nil)
        }
        public func encode(to encoder: Encoder) throws {
            try name.encode(to: encoder)
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(code, forKey: .code)
            try c.encode(unit, forKey: .unit)
            try c.encode(group, forKey: .group)
            if isCombined { try c.encode([String](), forKey: .of) }
        }
    }
    public struct GroupName: Codable, Hashable, Sendable {
        public var group: Group
        public var name: Name
        public init(group: Group, name: Name) { self.group = group; self.name = name }
        enum CodingKeys: String, CodingKey { case group = "code" }
        public init(from decoder: Decoder) throws {
            group = try decoder.container(keyedBy: CodingKeys.self).decode(Group.self, forKey: .group)
            name = try Name(from: decoder)
        }
        public func encode(to encoder: Encoder) throws {
            try name.encode(to: encoder)
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(group, forKey: .group)
        }
    }
    public var groups: [GroupName]
    /// In the order of the screen.
    public var nutrients: [Item]

    public init(groups: [GroupName], nutrients: [Item]) { self.groups = groups; self.nutrients = nutrients }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        groups = c.list(.groups)
        nutrients = try c.requiredList(.nutrients)
    }
}

extension KeyedDecodingContainer {
    /// {"vitamin_c_mg": ...}. nil when the field is missing or not an object; what cannot be read is left out, the rest stays.
    func byCode<T: Decodable>(_ key: Key, _ type: T.Type = T.self) -> [String: T]? {
        guard let c = try? nestedContainer(keyedBy: AnyKey.self, forKey: key) else { return nil }
        var out: [String: T] = [:]
        for k in c.allKeys { if let v = c.maybe(k, T.self) { out[k.stringValue] = v } }
        return out
    }
    /// The same with numbers; unknown ones (null) are left out, never 0.
    func amounts(_ key: Key) -> [String: Double]? {
        guard let c = try? nestedContainer(keyedBy: AnyKey.self, forKey: key) else { return nil }
        var out: [String: Double] = [:]
        for k in c.allKeys { if let v = c.number(k) { out[k.stringValue] = v } }
        return out
    }
}
