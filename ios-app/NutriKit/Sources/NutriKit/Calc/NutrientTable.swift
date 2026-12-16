import Foundation

// What the screens say about vitamins and minerals. The same rules as in the web app (Nutrients.tsx): "≥" when a part of the food does
// not know the nutrient, "—" when all of it does not, never 0.

/// One nutrient of the list: what is known, against the norm.
public struct NutrientRow: Hashable, Sendable, Identifiable {
    public let item: NutrientCatalogue.Item
    public let sum: NutrientSum?
    public let norm: NutrientNorm?
    /// nil: "—".
    public let value: Double?
    /// Of the norm. nil: there is no norm or the value is unknown.
    public let percent: Double?
    /// "≥": there is at least this much.
    public let isLowerBound: Bool
    /// The food that knows this nutrient has none of it, and the rest does not say. "At least 0" tells nothing, so it counts as not known.
    public let isBlank: Bool
    public var id: String { item.code }

    public init(_ item: NutrientCatalogue.Item, sum: NutrientSum?, norm: NutrientNorm?) {
        self.item = item; self.sum = sum; self.norm = norm
        let mark = sum?.isLowerBound ?? false
        let isNothing = mark && (sum?.value == 0 || sum?.percent == 0)
        isBlank = isNothing
        value = isNothing ? nil : sum?.value
        percent = isNothing ? nil : sum?.percent
        isLowerBound = mark && !isNothing
    }

    /// Counts for "5 of 27 reach the norm": vitamins and minerals with a norm. Not sodium: there more is a risk, not a success.
    public var isCounted: Bool {
        (item.group == .vitamins || item.group == .minerals) && norm?.value != nil && norm?.riskLimit == nil && !item.isCombined
    }
    public var isReached: Bool { percent.map { $0 >= 100 } ?? false }

    /// The part of the calories whose food knows the value, in per cent, when that is worth saying.
    public var knownShare: Double? {
        guard isLowerBound, let c = sum?.coverage, c < 0.995 else { return nil }
        return c * 100
    }
    /// How much of the value an AI has estimated. nil: nothing.
    public var estimated: Double? { sum.flatMap { $0.fromEstimates > 0 ? $0.fromEstimates : nil } }

    public enum Excess: Hashable, Sendable {
        /// More than the tolerable upper level.
        case upperLimit(Double)
        /// More than is recommended: sodium.
        case riskLimit(Double)
    }
    public var excess: Excess? {
        guard let value else { return nil }
        if let l = norm?.upperLimit, value > l { return .upperLimit(l) }
        if let l = norm?.riskLimit, value > l { return .riskLimit(l) }
        return nil
    }

    /// One entry that gave a part of the value.
    public struct Source: Hashable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let amount: Double
        /// Of the value of the row, in per cent.
        public let share: Double
        /// Estimated, or read from similar foods: "≈". Of a dish only the parts that bring this nutrient count.
        public let isApproximate: Bool
        /// A dish that knows it only for some parts has at least so much: "≥".
        public let isLowerBound: Bool

        public init(id: String, name: String, amount: Double, share: Double, isApproximate: Bool, isLowerBound: Bool = false) {
            self.id = id; self.name = name; self.amount = amount; self.share = share; self.isApproximate = isApproximate; self.isLowerBound = isLowerBound
        }
    }
    /// The entries that gave it, the richest first, at most six. Empty for an average and when nothing is known.
    public func sources(in entries: [DiaryEntry]) -> [Source] {
        guard let value, value > 0 else { return [] }
        let all = entries.compactMap { e -> Source? in
            guard let a = e.amount(of: item.code) else { return nil }
            return Source(id: e.id, name: e.name, amount: a.value, share: a.value / value * 100, isApproximate: a.mark == .approximate,
                          isLowerBound: a.mark == .atLeast)
        }
        return Array(all.stablySorted { $0.amount > $1.amount }.prefix(6))
    }
}

/// All nutrients of a day, or their averages over a period.
public struct NutrientTable: Hashable, Sendable {
    /// In the order of the catalogue.
    public let rows: [NutrientRow]
    /// Those that count for "n of m reach the norm".
    public let main: [NutrientRow]
    /// A norm stands for a sex or an age the profile does not say.
    public let hasAssumedNorms: Bool
    private let groupNames: [NutrientCatalogue.GroupName]

    public init(_ catalogue: NutrientCatalogue, sums: [String: NutrientSum], norms: [String: NutrientNorm]) {
        let all = catalogue.nutrients.map { NutrientRow($0, sum: sums[$0.code], norm: norms[$0.code]) }
        rows = all
        main = all.filter { $0.isCounted }
        hasAssumedNorms = norms.values.contains { $0.isAssumed }
        groupNames = catalogue.groups
    }
    /// nil when there is nothing to show: no entries, or a server without vitamins.
    public init?(_ catalogue: NutrientCatalogue, day: DiaryDay) {
        guard let sums = day.nutrients, let norms = day.norms, !day.entries.isEmpty else { return nil }
        self.init(catalogue, sums: sums, norms: norms)
    }
    public init?(_ catalogue: NutrientCatalogue, stats: PeriodStats) {
        guard let sums = stats.nutrients, let norms = stats.norms, stats.loggedDays > 0 else { return nil }
        self.init(catalogue, sums: sums, norms: norms)
    }

    public func main(_ group: NutrientCatalogue.Group) -> [NutrientRow] { main.filter { $0.item.group == group } }
    public var reachedCount: Int { main.filter { $0.isReached }.count }
    public func reachedCount(_ group: NutrientCatalogue.Group) -> Int { main(group).filter { $0.isReached }.count }

    /// Known and under the norm, the furthest first.
    public var below: [NutrientRow] {
        main.filter { $0.percent != nil && !$0.isReached }.stablySorted { ($0.percent ?? 0) < ($1.percent ?? 0) }
    }
    /// None of the food knows them.
    public var unknown: [NutrientRow] { main.filter { $0.percent == nil } }
    /// The three furthest from the norm. Only where most of the food knows the value: otherwise the data is missing, not the vitamin.
    public var furthest: [NutrientRow] { Array(below.filter { ($0.sum?.coverage ?? 0) >= 0.6 }.prefix(3)) }

    /// The rest of a group: what does not count for the norm, but has a value. A nutrient with neither has nothing to say.
    public func rest(_ group: NutrientCatalogue.Group) -> [NutrientRow] {
        rows.filter { $0.item.group == group && !$0.isCounted && $0.value != nil }
    }

    /// Carbohydrates, fats and so on: folded, each with what is asked about most.
    public struct OtherGroup: Hashable, Sendable, Identifiable {
        public let group: NutrientCatalogue.Group
        public let name: NutrientCatalogue.Name
        public let rows: [NutrientRow]
        public let highlights: [NutrientRow]
        public var id: String { group.rawValue }
    }
    public var others: [OtherGroup] {
        let order: [NutrientCatalogue.Group] = [.carbs, .fats, .protein, .general]
        let asked: [NutrientCatalogue.Group: [String]] = [.carbs: ["fiber_g", "sugars_g"], .fats: ["sat_fat_g", "omega3_g"],
                                                          .protein: ["protein_g", "leucine_g"], .general: ["water_g", "caffeine_mg"]]
        let known = groupNames.filter { $0.group != .vitamins && $0.group != .minerals }
        let sorted = order.compactMap { g in known.first { $0.group == g } } + known.filter { !order.contains($0.group) }
        return sorted.compactMap { g -> OtherGroup? in
            let own = rest(g.group)
            guard !own.isEmpty else { return nil }
            let highlights = (asked[g.group] ?? []).compactMap { code in own.first { $0.item.code == code } }
            return OtherGroup(group: g.group, name: g.name, rows: own, highlights: highlights)
        }
    }
}

/// "Where the numbers come from": which share of the calories of the day has a full composition, vitamins of similar foods, an estimate, or none.
public struct NutrientOrigin: Hashable, Sendable, Identifiable {
    public enum Kind: String, CaseIterable, Hashable, Sendable { case table, similar, guess, none }
    public let kind: Kind
    /// 0...1 of the calories.
    public let share: Double
    /// Every food once.
    public let names: [String]
    public var id: String { kind.rawValue }

    public init(kind: Kind, share: Double, names: [String] = []) { self.kind = kind; self.share = share; self.names = names }

    /// Of an ordinary entry. A dish counts by its parts: `parts(of:)`.
    public static func kind(of e: DiaryEntry) -> Kind {
        if !e.similar.isEmpty { return .similar }
        if e.dataSource == .aiEstimate || (e.dataSource == nil && e.isEstimated) { return .guess }
        return (e.micros ?? [:]).isEmpty ? .none : .table
    }
    /// Of one part of a dish.
    public static func kind(of p: DishPart) -> Kind {
        if !p.similar.isEmpty { return .similar }
        if p.isEstimated { return .guess }
        return p.hasMicros ? .table : .none
    }
    /// Only the kinds there are, in the order of `Kind`. Empty when no calories are known. The parts of a dish count each for itself, so one
    /// estimated sauce does not make the dish a guess.
    public static func parts(of entries: [DiaryEntry]) -> [NutrientOrigin] {
        let known: [(name: String, kcal: Double, kind: Kind)] = entries.flatMap { e -> [(name: String, kcal: Double, kind: Kind)] in
            if e.isDish {
                return e.components.compactMap { p in (p.nutrients.kcal ?? 0) > 0 ? (p.name, p.nutrients.kcal!, kind(of: p)) : nil }
            }
            guard let kcal = e.nutrients.kcal, kcal > 0 else { return [] }
            return [(e.name, kcal, kind(of: e))]
        }
        let all = known.reduce(0) { $0 + $1.kcal }
        guard all > 0 else { return [] }
        return Kind.allCases.compactMap { kind -> NutrientOrigin? in
            let of = known.filter { $0.kind == kind }
            guard !of.isEmpty else { return nil }
            var seen: Set<String> = []
            return NutrientOrigin(kind: kind, share: of.reduce(0) { $0 + $1.kcal } / all, names: of.map(\.name).filter { seen.insert($0).inserted })
        }
    }
}

extension Array {
    /// Equal ones stay in their order: `sorted(by:)` does not promise that.
    func stablySorted(by isBefore: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { a, b in isBefore(a.element, b.element) || (!isBefore(b.element, a.element) && a.offset < b.offset) }.map(\.element)
    }
}

extension NumberText {
    /// Decimals for two significant digits: 0.034, 1.7, 23, 456.
    private static func decimals(_ v: Double) -> Int { v >= 9.95 || v <= 0 || !v.isFinite ? 0 : Swift.min(6, 1 - Int(log10(v).rounded(.down))) }
    /// Vitamins go from micrograms to grams: two significant digits. nil is "—".
    public func significant(_ value: Double?, isLowerBound: Bool = false) -> String {
        total(value, isIncomplete: isLowerBound, digits: value.map(Self.decimals) ?? 0)
    }
    /// "0.9 of 1.2": as many decimals as the norm has, more only where the value would look like 0.
    public func like(_ value: Double, norm: Double, isLowerBound: Bool = false) -> String {
        let d = Self.decimals(norm)
        return total(value, isIncomplete: isLowerBound, digits: value > 0 && value < 0.5 / pow(10, Double(d)) ? Self.decimals(value) : d)
    }
    /// "17%", in Russian and Lithuanian "17 %".
    public func percent(_ value: Double?, isLowerBound: Bool = false) -> String {
        guard value != nil else { return Self.unknown }
        return total(value, isIncomplete: isLowerBound) + (language == .en ? "%" : "\u{A0}%")
    }
}
