import Foundation

/// A measure of the food databases, by the code of the server. It may add new ones: an unknown code is no measure, and the grams speak.
public enum PortionUnit: String, Codable, Sendable, Hashable, CaseIterable {
    case cup, tbsp, tsp, oz, lb, slice, piece, serving, package, can, bottle, jar, bar, steak, fillet, small, medium, large
    case fluidOunce = "fl_oz"
}

/// What the name of a portion says, taken apart by the server (from 0.6.0 on): "0.5 cup, chopped" is a half of a cup, "chopped".
public struct PortionMeasure: Hashable, Sendable {
    public var count: Double
    /// nil: not a common measure; `text` then is all of the name but the number.
    public var unit: PortionUnit?
    /// In the language of the database, English for the catalogue.
    public var text: String?
    public init(count: Double = 1, unit: PortionUnit?, text: String? = nil) { self.count = count; self.unit = unit; self.text = text }
}

/// A named amount ("1 large" = 50). `grams` is in the food's basis units (g or ml).
public struct FoodPortion: Codable, Hashable, Sendable {
    public var name: String
    public var grams: Double
    /// nil: an older server, or a portion made on this phone.
    public var measure: PortionMeasure?
    public init(name: String, grams: Double, measure: PortionMeasure? = nil) { self.name = name; self.grams = grams; self.measure = measure }

    enum CodingKeys: String, CodingKey { case name, grams = "g", count, unit, text }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.text(.name) ?? ""
        guard let g = c.number(.grams), g > 0 else {
            throw DecodingError.dataCorruptedError(forKey: .grams, in: c, debugDescription: "a portion needs a weight")
        }
        grams = g
        guard c.contains(.count) || c.contains(.unit) else { return }
        measure = PortionMeasure(count: c.number(.count).flatMap { $0 > 0 ? $0 : nil } ?? 1, unit: c.text(.unit).flatMap(PortionUnit.init(rawValue:)),
                                 text: c.text(.text).flatMap { $0.isEmpty ? nil : $0 })
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(grams, forKey: .grams)
        guard let measure else { return }
        try c.encode(measure.count, forKey: .count)
        try c.encodeIfPresent(measure.unit, forKey: .unit)
        try c.encodeIfPresent(measure.text, forKey: .text)
    }
}

/// An amount to tap: 28 g, "1 slice".
public struct PortionChoice: Hashable, Sendable {
    /// In the food's basis units (g or ml).
    public var grams: Double
    /// nil: nothing to call it by, the grams speak.
    public var name: String?
    public init(grams: Double, name: String? = nil) { self.grams = grams; self.name = name }
}

// The amounts the app offers. The rules and the words are those of the web (portions.ts); change both together. Both are compared on
// real foods in PortionTests.
extension Food {
    /// false: a server before 0.6.0 or a food made on this phone. Then the portions have only the names they came with.
    public var hasMeasures: Bool { portions.contains { $0.measure != nil } }

    /// What a tap on "+" logs: the last amount; else one thing, slice, cup or package; else a spoon of what is eaten by the spoon (oil, honey,
    /// salt); else 100. Whole grams, at least one.
    public func quickAmount(_ language: AppLanguage) -> PortionChoice {
        if let last { return PortionChoice(grams: Self.whole(last)) }
        // An older server says nothing about the measure: its first portion, in grams.
        guard hasMeasures else { return PortionChoice(grams: Self.whole(portions.first?.grams ?? 100)) }
        guard let p = usualPortion else { return PortionChoice(grams: 100) }
        return PortionChoice(grams: Self.whole(p.grams), name: Self.name(p, language, isOwn: language == .en, hasText: false))
    }
    /// What the sheet with the amount opens with: the same, but a teaspoon of 4.7 g stays 4.7.
    public func startAmount(_ language: AppLanguage) -> Double {
        if let last { return Self.tidy(last) }
        let quick = quickAmount(language)
        return portionChoices(language).first { Self.isSame($0, quick) }?.grams ?? quick.grams
    }
    /// The portions to choose from: the one of "+" first, then those with a name. Two that read the same are one.
    public func portionChoices(_ language: AppLanguage) -> [PortionChoice] {
        let isOwn = isMine || language == .en
        var seen = Set<PortionChoice>()
        let all = portions.map { PortionChoice(grams: Self.tidy($0.grams), name: Self.name($0, language, isOwn: isOwn)) }.filter { seen.insert($0).inserted }
        let sorted = all.filter { $0.name != nil } + all.filter { $0.name == nil }
        let quick = quickAmount(language)
        guard last == nil, let first = sorted.firstIndex(where: { Self.isSame($0, quick) }) else { return sorted }
        return [sorted[first]] + sorted[..<first] + sorted[(first + 1)...]
    }

    private var last: Double? { lastGrams.flatMap { $0 > 0 ? $0 : nil } }
    /// The portion of "+". One that nobody eats at once (a cup of butter is 227 g and 1,630 kcal, a melon 800 g, a cup of salt) is passed over,
    /// as is a sachet.
    private var usualPortion: FoodPortion? {
        // One's own food and one from a label have the portion the person or the maker gave them.
        if isMine || source == .openFoodFacts, let given = portions.first { return given }
        func amount(_ n: Nutrient, _ grams: Double) -> Double { (per100[n] ?? 0) * grams / 100 }
        /// 5 g are all the salt of a day.
        func isSalty(_ p: FoodPortion) -> Bool { amount(.salt, p.grams) > 5 }
        func fits(_ p: FoodPortion) -> Bool {
            !isSalty(p) && p.grams >= (p.measure?.unit == .package ? 20 : 5) && p.grams <= 400 && amount(.kcal, p.grams) <= 400
        }
        func first(_ units: [PortionUnit], _ fits: (FoodPortion) -> Bool) -> FoodPortion? {
            portions.first { p in p.measure?.unit.map(units.contains) ?? false && fits(p) }
        }
        // A thing one takes whole comes before a cup of it cut up: an apple, not "a cup of quarters".
        let things: [[PortionUnit]] = [[.medium], [.piece, .large, .small], [.slice], [.cup], [.package]]
        if let thing = things.lazy.compactMap({ first($0, fits) }).first { return thing }
        // 100 g of it is a lot.
        guard amount(.kcal, 100) >= 240 || amount(.salt, 100) > 5 else { return nil }
        return first([.tbsp]) { !isSalty($0) } ?? first([.tsp]) { _ in true }
    }

    /// "1 slice", "0,5 чашки". The catalogue writes what it adds ("chopped") in English, so that stands only on English screens; a food of one's
    /// own is named in one's own words.
    private static func name(_ p: FoodPortion, _ language: AppLanguage, isOwn: Bool, hasText: Bool = true) -> String? {
        guard let measure = p.measure, let word = measure.unit.flatMap({ $0.words(measure.count, language) }) else {
            // Ounces and pounds mean nothing in Russian and Lithuanian.
            let isForeign = [.oz, .lb, .fluidOunce].contains(p.measure?.unit)
            return p.measure == nil || (isOwn && !isForeign && p.name.utf16.count <= 40) ? (p.name.isEmpty ? nil : p.name) : nil
        }
        guard isOwn, hasText, let text = measure.text, text.utf16.count <= 30 else { return word }
        return word + ", " + text
    }
    private static func isSame(_ choice: PortionChoice, _ quick: PortionChoice) -> Bool {
        guard let name = quick.name, let label = choice.name else { return false }
        return label.hasPrefix(name) && NutritionMath.round(choice.grams) == quick.grams
    }
    /// Whole grams; under 10 one decimal, or a teaspoon of 4.5 g would be off by a tenth.
    static func tidy(_ grams: Double) -> Double { NutritionMath.round(grams, digits: grams < 10 ? 1 : 0) }
    private static func whole(_ grams: Double) -> Double { max(1, NutritionMath.round(grams)) }
}

// MARK: - The words

extension PortionUnit {
    /// "2 чашки", "0,5 puodelio". nil: no such measure in this language.
    func words(_ count: Double, _ language: AppLanguage) -> String? {
        guard let forms = language == .en ? english : language == .ru ? russian : lithuanian else { return nil }
        return NumberText(language)(count, digits: 2) + "\u{A0}" + forms[language == .en ? (count > 1 ? 1 : 0) : Self.form(count, language)]
    }
    /// One, two to four, five and more, a fraction. In Lithuanian "few" goes up to nine.
    private static func form(_ count: Double, _ language: AppLanguage) -> Int {
        guard count == count.rounded() else { return 3 }
        let n = Int(min(count, 1e9)), tail = n % 10, teens = (11...19).contains(n % 100)
        if tail == 1, !teens { return 0 }
        return (2...(language == .ru ? 4 : 9)).contains(tail) && !teens ? 1 : 2
    }
    private var english: [String]? {
        switch self {
        case .cup: ["cup", "cups"]
        case .tbsp: ["tbsp", "tbsp"]
        case .tsp: ["tsp", "tsp"]
        case .oz: ["oz", "oz"]
        case .lb: ["lb", "lb"]
        case .fluidOunce: ["fl\u{A0}oz", "fl\u{A0}oz"]
        case .slice: ["slice", "slices"]
        case .piece: ["piece", "pieces"]
        case .serving: ["portion", "portions"]
        case .package: ["package", "packages"]
        case .can: ["can", "cans"]
        case .bottle: ["bottle", "bottles"]
        case .jar: ["jar", "jars"]
        case .bar: ["bar", "bars"]
        case .steak: ["steak", "steaks"]
        case .fillet: ["fillet", "fillets"]
        case .small: ["small", "small"]
        case .medium: ["medium", "medium"]
        case .large: ["large", "large"]
        }
    }
    private var russian: [String]? {
        switch self {
        case .cup: ["чашка", "чашки", "чашек", "чашки"]
        case .tbsp: ["ст.\u{A0}ложка", "ст.\u{A0}ложки", "ст.\u{A0}ложек", "ст.\u{A0}ложки"]
        case .tsp: ["ч.\u{A0}ложка", "ч.\u{A0}ложки", "ч.\u{A0}ложек", "ч.\u{A0}ложки"]
        case .oz, .lb, .fluidOunce: nil
        case .slice: ["ломтик", "ломтика", "ломтиков", "ломтика"]
        case .piece: ["шт.", "шт.", "шт.", "шт."]
        case .serving: ["порция", "порции", "порций", "порции"]
        case .package: ["упаковка", "упаковки", "упаковок", "упаковки"]
        case .can, .jar: ["банка", "банки", "банок", "банки"]
        case .bottle: ["бутылка", "бутылки", "бутылок", "бутылки"]
        case .bar: ["батончик", "батончика", "батончиков", "батончика"]
        case .steak: ["стейк", "стейка", "стейков", "стейка"]
        case .fillet: ["филе", "филе", "филе", "филе"]
        case .small: ["маленькая\u{A0}шт.", "маленькие\u{A0}шт.", "маленьких\u{A0}шт.", "маленькой\u{A0}шт."]
        case .medium: ["средняя\u{A0}шт.", "средние\u{A0}шт.", "средних\u{A0}шт.", "средней\u{A0}шт."]
        case .large: ["крупная\u{A0}шт.", "крупные\u{A0}шт.", "крупных\u{A0}шт.", "крупной\u{A0}шт."]
        }
    }
    private var lithuanian: [String]? {
        switch self {
        case .cup: ["puodelis", "puodeliai", "puodelių", "puodelio"]
        case .tbsp: ["valg.\u{A0}šaukštas", "valg.\u{A0}šaukštai", "valg.\u{A0}šaukštų", "valg.\u{A0}šaukšto"]
        case .tsp: ["arbat.\u{A0}šaukštelis", "arbat.\u{A0}šaukšteliai", "arbat.\u{A0}šaukštelių", "arbat.\u{A0}šaukštelio"]
        case .oz, .lb, .fluidOunce: nil
        case .slice: ["griežinėlis", "griežinėliai", "griežinėlių", "griežinėlio"]
        case .piece: ["vnt.", "vnt.", "vnt.", "vnt."]
        case .serving: ["porcija", "porcijos", "porcijų", "porcijos"]
        case .package: ["pakuotė", "pakuotės", "pakuočių", "pakuotės"]
        case .can: ["skardinė", "skardinės", "skardinių", "skardinės"]
        case .bottle: ["butelis", "buteliai", "butelių", "butelio"]
        case .jar: ["stiklainis", "stiklainiai", "stiklainių", "stiklainio"]
        case .bar: ["batonėlis", "batonėliai", "batonėlių", "batonėlio"]
        case .steak: ["kepsnys", "kepsniai", "kepsnių", "kepsnio"]
        case .fillet: ["filė", "filė", "filė", "filė"]
        case .small: ["mažas\u{A0}vnt.", "maži\u{A0}vnt.", "mažų\u{A0}vnt.", "mažo\u{A0}vnt."]
        case .medium: ["vidutinis\u{A0}vnt.", "vidutiniai\u{A0}vnt.", "vidutinių\u{A0}vnt.", "vidutinio\u{A0}vnt."]
        case .large: ["didelis\u{A0}vnt.", "dideli\u{A0}vnt.", "didelių\u{A0}vnt.", "didelio\u{A0}vnt."]
        }
    }
}
