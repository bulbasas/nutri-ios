import Foundation

// What only the card of one food or recipe says (server 0.6.0 and newer, `GET /foods/:id` and `GET /recipes/:id`): the score up to 100, the whole
// composition and where the numbers come from. An older server sends none of it: then everything here is nil and the screens do without.

/// The score of the composition up to 100. It describes the food: there is no "allowed" and no "forbidden" in it.
public struct FoodScore: Codable, Hashable, Sendable {
    /// Why there is no number.
    public struct Reason: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        /// The parts are there; those that are not known have no points.
        public static let incomplete = Reason(rawValue: "incomplete")
        /// Under 10 kcal in 100 g: water, tea, broth. No parts.
        public static let littleEnergy = Reason(rawValue: "little_energy")
        /// Salt, spices, yeast: eaten by the gram. No parts.
        public static let smallAmounts = Reason(rawValue: "small_amounts")
        public static let alcohol = Reason(rawValue: "alcohol")
        /// The norms are those of adults.
        public static let babyFood = Reason(rawValue: "baby_food")
    }
    public struct Part: Codable, Hashable, Sendable {
        public struct Key: OpenValue {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let proteinFiber = Key(rawValue: "protein_fiber")
            public static let micronutrients = Key(rawValue: "micronutrients")
            public static let sugarSatFat = Key(rawValue: "sugar_sat_fat")
            public static let salt = Key(rawValue: "salt")
        }
        /// One of the richest vitamins and minerals: % of the daily norm in 100 kcal.
        public struct Top: Codable, Hashable, Sendable {
            public var code: String
            public var percent: Double
            public init(code: String, percent: Double) { self.code = code; self.percent = percent }
            enum CodingKeys: String, CodingKey { case code, percent }
            public init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                self.init(code: try c.requiredText(.code), percent: c.number(.percent) ?? 0)
            }
        }
        /// The numbers behind the points. nil: unknown, never 0.
        public struct Values: Codable, Hashable, Sendable {
            /// In 100 kcal.
            public var protein: Double?
            public var fiber: Double?
            /// Vitamins and minerals known, of `total` (20).
            public var known: Int?
            public var total: Int?
            public var top: [Top]
            /// % of the calories.
            public var sugarPercent: Double?
            public var satFatPercent: Double?
            /// "added", "free", "natural", or "total": the database does not tell added sugar from natural, so all of it counts.
            public var sugarKind: String?
            public var saltPer100kcal: Double?
            /// The codes of what is missing for the points.
            public var missing: [String]

            public init(protein: Double? = nil, fiber: Double? = nil, known: Int? = nil, total: Int? = nil, top: [Top] = [], sugarPercent: Double? = nil,
                        satFatPercent: Double? = nil, sugarKind: String? = nil, saltPer100kcal: Double? = nil, missing: [String] = []) {
                self.protein = protein; self.fiber = fiber; self.known = known; self.total = total; self.top = top
                self.sugarPercent = sugarPercent; self.satFatPercent = satFatPercent; self.sugarKind = sugarKind
                self.saltPer100kcal = saltPer100kcal; self.missing = missing
            }
            enum CodingKeys: String, CodingKey {
                case protein = "protein_g", fiber = "fiber_g", known, total, top, sugarPercent = "sugar_percent", satFatPercent = "sat_fat_percent"
                case sugarKind = "sugar_kind", saltPer100kcal = "salt_g_per_100kcal", missing
            }
            public init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                self.init(protein: c.number(.protein), fiber: c.number(.fiber), known: c.int(.known), total: c.int(.total), top: c.list(.top),
                          sugarPercent: c.number(.sugarPercent), satFatPercent: c.number(.satFatPercent), sugarKind: c.text(.sugarKind),
                          saltPer100kcal: c.number(.saltPer100kcal), missing: c.list(.missing))
            }
        }

        public var key: Key
        /// nil: not known.
        public var points: Double?
        public var max: Double
        /// What gave the points: "protein", "fiber", "rich_in", "low", "natural_sugar", "sugar" ...; "unknown" without points.
        public var reason: String
        public var values: Values

        public init(key: Key, points: Double?, max: Double = 25, reason: String, values: Values = Values()) {
            self.key = key; self.points = points; self.max = max; self.reason = reason; self.values = values
        }
        enum CodingKeys: String, CodingKey { case key, points, max, reason, values }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let most = c.number(.max) ?? 25
            self.init(key: try c.decode(Key.self, forKey: .key), points: c.number(.points), max: most > 0 ? most : 25, reason: c.text(.reason) ?? "unknown",
                      values: c.maybe(.values) ?? Values())
        }
    }

    /// The sum of the four points. nil: see `reason`.
    public var value: Double?
    public var reason: Reason?
    /// Four, in the order of the server, or none.
    public var parts: [Part]

    public init(value: Double?, reason: Reason? = nil, parts: [Part] = []) { self.value = value; self.reason = reason; self.parts = parts }
    enum CodingKeys: String, CodingKey { case value, reason, parts }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(value: c.number(.value), reason: c.maybe(.reason), parts: c.list(.parts))
    }

    /// The codes of what is missing for the number, every one once. Vitamins and minerals are `Part.Key.micronutrients` itself.
    public var missing: [String] {
        var seen: Set<String> = []
        return parts.filter { $0.points == nil }.flatMap { $0.key == .micronutrients ? [Part.Key.micronutrients.rawValue] : $0.values.missing }
            .filter { seen.insert($0).inserted }
    }
}

/// Where the numbers of a food come from, as its licence asks to say it.
public struct FoodSourceInfo: Codable, Hashable, Sendable {
    /// "USDA FoodData Central, Foundation Foods"
    public var name: String
    /// One line: "USDA FoodData Central (CC0)".
    public var short: String?
    public var version: String?
    public var licence: String?
    public var licenceURL: URL?
    public var url: URL?
    public var attribution: String?
    /// What was changed, in English. `FoodDetails.changes` gives it in the language of the app where there is a translation.
    public var changes: String?

    public init(name: String, short: String? = nil, version: String? = nil, licence: String? = nil, licenceURL: URL? = nil, url: URL? = nil,
                attribution: String? = nil, changes: String? = nil) {
        self.name = name; self.short = short; self.version = version; self.licence = licence; self.licenceURL = licenceURL; self.url = url
        self.attribution = attribution; self.changes = changes
    }
    enum CodingKeys: String, CodingKey { case name, short, version, licence, licenceURL = "licence_url", url, attribution, changes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func link(_ key: CodingKeys) -> URL? { c.text(key).flatMap { $0.hasPrefix("https://") || $0.hasPrefix("http://") ? URL(string: $0) : nil } }
        func words(_ key: CodingKeys) -> String? { c.text(key).flatMap { $0.isEmpty ? nil : $0 } }
        self.init(name: try c.requiredText(.name), short: words(.short), version: words(.version), licence: words(.licence), licenceURL: link(.licenceURL),
                  url: link(.url), attribution: words(.attribution), changes: words(.changes))
    }
}

/// The card of one food (GET /foods/:id): the food as in the lists, and what only the card has.
public struct FoodDetails: Decodable, Hashable, Sendable {
    public var food: Food
    /// The whole composition in 100 g or ml, by the codes of `NutrientCatalogue`; unknown ones are left out, never 0. nil: an own food, or an
    /// older server. With `Food.similar` some of it is taken from similar foods.
    public var micros: [String: Double]?
    public var score: FoodScore?
    /// nil for own foods.
    public var source: FoodSourceInfo?
    /// Which database exactly: "usda_foundation", "frida", "off" ...
    public var dataSource: DataSource?
    /// The number of the food in its database (the fdcId of USDA).
    public var sourceID: String?
    /// The database does not know the fibre: the carbohydrates are written together with it.
    public var carbsWithFiber: Bool

    public init(food: Food, micros: [String: Double]? = nil, score: FoodScore? = nil, source: FoodSourceInfo? = nil, dataSource: DataSource? = nil,
                sourceID: String? = nil, carbsWithFiber: Bool = false) {
        self.food = food; self.micros = micros; self.score = score; self.source = source; self.dataSource = dataSource; self.sourceID = sourceID
        self.carbsWithFiber = carbsWithFiber
    }
    enum CodingKeys: String, CodingKey { case micros, score, source = "source_info", dataSource = "data_source", sourceID = "source_id", carbsWithFiber = "carbs_with_fiber" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(food: try Food(from: decoder), micros: c.amounts(.micros), score: c.maybe(.score), source: c.maybe(.source), dataSource: c.maybe(.dataSource),
                  sourceID: c.text(.sourceID), carbsWithFiber: c.flag(.carbsWithFiber) ?? false)
    }

    /// "USDA FoodData Central, Foundation Foods, № 747447". nil: an own food, the screen says so in its words.
    public var sourceLine: String? {
        let name = source?.name ?? dataSource.flatMap { Self.names[$0.rawValue] }
        guard let name else { return food.isMine ? nil : food.attribution }
        return name + (sourceID.map { dataSource == .openFoodFacts ? "" : ", № " + $0 } ?? "")
    }
    private static let names = ["usda_foundation": "USDA Foundation", "usda_sr": "USDA SR Legacy", "usda_branded": "USDA Branded", "frida": "Frida",
                                "fineli": "Fineli", "off": "Open Food Facts"]
}

extension DataSource {
    public static let openFoodFacts = DataSource(rawValue: "off")
    /// The three parts of USDA FoodData Central: one text of what was changed.
    public var isUSDA: Bool { rawValue.hasPrefix("usda_") }
}

/// A nutrient that only some ingredients of a dish know: there is at least `value` in 100 g.
public struct PartialAmount: Codable, Hashable, Sendable {
    public var value: Double
    /// 0...1 of the calories come from ingredients that know it.
    public var coverage: Double

    public init(value: Double, coverage: Double) { self.value = value; self.coverage = coverage }
    enum CodingKeys: String, CodingKey { case value, coverage }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let v = c.number(.value) else { throw DecodingError.dataCorruptedError(forKey: .value, in: c, debugDescription: "an amount needs a value") }
        self.init(value: v, coverage: min(1, max(0, c.number(.coverage) ?? 0)))
    }
}
