import Foundation
import NutriKit

// "What fills the gaps", as on the website: meals the person has already eaten, and own recipes, that fit into what is left of
// the day and bring the most of what is missing. Nothing is made up here: the amounts are those of the diary, the composition is the one the
// server gives with every entry (GET /gaps). No SwiftUI here: tested on Linux.

/// A part of a meal in the amount it was eaten, or a portion of an own recipe.
struct GapsItem: Hashable, Sendable {
    /// The same food is the same part, in any meal.
    let key: String
    let name: String
    let foodID: String?
    let recipeID: String?
    /// nil: a free entry without a weight, it is taken whole.
    let grams: Double?
    /// "g" or "ml".
    let unit: String
    let isEstimated: Bool
    /// For `grams`.
    let nutrients: Nutrients
    /// For `grams`. nil: nobody knows them. Of a dish also what only some of its parts know: see `atLeast`.
    let micros: [String: Double]?
    /// The codes a dish knows only for some parts: there is at least so much ("≥"). One sauce without vitamins does not make the dish unknown.
    let atLeast: Set<String>
    /// The entry of a dish as it was: logged again as a dish of the same parts, in the same proportion.
    let dish: DiaryEntry?

    init(_ e: DiaryEntry) {
        key = e.foodID ?? e.recipeID ?? e.name
        name = e.name; foodID = e.foodID; recipeID = e.recipeID; grams = e.grams
        unit = e.unit == "ml" ? "ml" : "g"
        isEstimated = e.isEstimated
        nutrients = e.nutrients
        if e.isDish, (e.grams ?? 0) > 0 {
            dish = e
            micros = e.microsWithPartial
            atLeast = e.partlyKnown
        } else {
            dish = nil
            micros = e.micros
            atLeast = []
        }
    }
    /// One portion. A nutrient that not all ingredients know is left out: the server gives only a lower bound for it.
    init(recipe r: Recipe) {
        key = r.id; name = r.name; foodID = nil; recipeID = r.id; grams = r.servingGrams; unit = "g"
        isEstimated = r.items?.contains { $0.foodID == nil } ?? false
        nutrients = r.perServing
        let part = r.microsPartial ?? [:], k = r.servingGrams / 100
        micros = r.micros.map { all in all.filter { part[$0.key] == nil }.mapValues { $0 * k } }
        atLeast = []; dish = nil
    }
    private init(_ i: GapsItem, grams: Double?, nutrients: Nutrients, micros: [String: Double]?) {
        key = i.key; name = i.name; foodID = i.foodID; recipeID = i.recipeID; unit = i.unit; isEstimated = i.isEstimated
        atLeast = i.atLeast; dish = i.dish
        self.grams = grams; self.nutrients = nutrients; self.micros = micros
    }

    /// `k` times as much. Unknown stays unknown.
    func scaled(_ k: Double) -> GapsItem {
        GapsItem(self, grams: grams.map { $0 * k }, nutrients: NutritionMath.exact(nutrients, quantity: k * 100), micros: micros?.mapValues { $0 * k })
    }
    /// In other grams: as typed. A free entry without a weight stays whole.
    func weighing(_ new: Double) -> GapsItem {
        guard let grams, grams > 0 else { return self }
        return scaled(new / grams)
    }

    func entry(date: DiaryDate, meal: Meal) -> NewEntry {
        // A dish again as a dish of the same parts.
        if let dish, let grams, let again = NewEntry.dish(dish, grams: grams, date: date, meal: meal) { return again }
        // As the site sends them: a tenth of a gram.
        let g = grams.map { ($0 * 10).rounded() / 10 }
        return NewEntry.again(name: name, foodID: foodID, recipeID: recipeID, grams: g, unit: unit, nutrients: nutrients, micros: micros,
                              isEstimated: isEstimated, date: date, meal: meal)
    }
}

/// A meal to offer: a set of foods eaten before, or a portion of an own recipe.
struct GapsOption: Hashable, Identifiable, Sendable {
    let id: String
    var items: [GapsItem]
    var kcal: Double
    /// How often this very set of foods is in the diary; 0: a recipe.
    var times: Int
    let last: DiaryDate?
    /// The portion was made smaller to fit into the day, in per cent of the calories.
    var cut: Int?

    init(id: String, items: [GapsItem], times: Int, last: DiaryDate?, cut: Int? = nil) {
        self.id = id; self.items = items; kcal = GapsPlan.kcal(items); self.times = times; self.last = last; self.cut = cut
    }
    var title: String { items.map(\.name).joined(separator: " + ") }
}

/// A sum of a vitamin now and with the meal. Unknown on both sides stays unknown; a part that does not know it makes the sum "at least".
struct WithMeal: Hashable, Sendable {
    let now: Double?
    let then: Double?
    let isLowerBound: Bool
}

/// What the page is counted from: the answer of the server and the names of the nutrients.
struct GapsPlan: Sendable {
    let sources: GapsSources
    /// The vitamins of today against the norms.
    let table: NutrientTable
    var day: DiaryDay { sources.day }

    init(_ sources: GapsSources, catalogue: NutrientCatalogue) {
        self.sources = sources
        table = NutrientTable(catalogue, sums: sources.day.nutrients ?? [:], norms: sources.day.norms ?? [:])
    }

    // MARK: When it is offered

    /// What is left of the calorie target. nil without a target. It is a most when some entries of the day do not know their calories.
    static func left(_ day: DiaryDay) -> Double? {
        guard let goal = day.goals?.kcal, goal > 0 else { return nil }
        return goal - (day.totals.kcal ?? 0)
    }
    /// Worth offering: today, with vitamins and a calorie target, a good part of the day logged, room for a meal. The page asks the server,
    /// so without a network the link is not there.
    static func canOffer(_ day: DiaryDay, isOnline: Bool) -> Bool {
        guard isOnline, day.date == day.today, day.nutrients != nil, day.norms != nil, let goal = day.goals?.kcal, let left = left(day) else { return false }
        return (day.totals.kcal ?? 0) >= 0.4 * goal && left >= 150
    }
    /// Dinner, or a snack when there was one.
    static func meal(_ day: DiaryDay) -> Meal { day.entries.contains { $0.meal == .dinner } ? .snack : .dinner }

    enum State: Hashable, Sendable {
        case noGoal, noNutrients
        /// Less than 50 kcal left.
        case noRoom
        /// Nothing fits, or nothing would help.
        case nothing
        case options([GapsOption])
    }
    var state: State {
        guard let left = Self.left(day) else { return .noGoal }
        guard day.nutrients != nil else { return .noNutrients }
        guard left >= 50 else { return .noRoom }
        let found = options(for: Self.meal(day))
        return found.isEmpty ? .nothing : .options(found)
    }

    // MARK: What a meal brings

    static func kcal(_ items: [GapsItem]) -> Double { items.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) } }

    static func withMeal(_ r: NutrientRow, _ items: [GapsItem]) -> WithMeal {
        let now = r.value, code = r.item.code, knowing = items.filter { $0.micros?[code] != nil }, known = knowing.compactMap { $0.micros?[code] }
        let then: Double? = now == nil && known.isEmpty ? nil : (now ?? 0) + known.reduce(0, +)
        // A dish that knows it only for some of its parts brings at least so much.
        let isPart = knowing.contains { $0.atLeast.contains(code) }
        return WithMeal(now: now, then: then, isLowerBound: then != nil && (r.isLowerBound || now == nil || known.count < items.count || isPart))
    }
    static func percent(_ value: Double?, _ r: NutrientRow) -> Double? {
        guard let value, let norm = r.norm?.value, norm > 0 else { return nil }
        return value / norm * 100
    }
    /// The salt of the day: sodium, the one with a limit of risk.
    var salt: NutrientRow? { table.rows.first { $0.norm?.riskLimit != nil } }

    /// How much a meal closes: every vitamin and mineral up to its norm counts the same, protein as three of them. What goes over the target of
    /// fat or carbs, or over the limit of sodium, is taken off.
    func gain(_ items: [GapsItem]) -> Double {
        var sum = 0.0
        for r in table.main {
            let w = Self.withMeal(r, items)
            sum += min(1, (Self.percent(w.then, r) ?? 0) / 100) - min(1, (Self.percent(w.now, r) ?? 0) / 100)
        }
        func total(_ n: Nutrient) -> Double { items.reduce(0) { $0 + ($1.nutrients[n] ?? 0) } }
        if let p = day.goals?.protein, p > 0 {
            let has = day.totals.protein ?? 0
            sum += 3 * (min(1, (has + total(.protein)) / p) - min(1, has / p))
        }
        for (n, goal) in [(Nutrient.fat, day.goals?.fat), (.carbs, day.goals?.carbs)] {
            guard let goal, goal > 0 else { continue }
            let now = day.totals[n] ?? 0
            sum -= 2 * max(0, (now + total(n) - max(goal, now)) / goal)
        }
        if let salt, let limit = salt.norm?.riskLimit, limit > 0 {
            let w = Self.withMeal(salt, items)
            sum -= 2 * max(0, ((w.then ?? 0) - max(limit, w.now ?? 0)) / limit)
        }
        return sum
    }

    /// The vitamins and minerals that reach the norm with the meal.
    func reach(_ items: [GapsItem]) -> Int { table.main.filter { (Self.percent(Self.withMeal($0, items).then, $0) ?? 0) >= 100 }.count }
    /// Those that reach it now.
    var reachedNow: Int { table.main.filter { ($0.percent ?? 0) >= 100 }.count }

    // MARK: The options

    /// At most three different ones, the most helpful first.
    func options(for meal: Meal) -> [GapsOption] {
        guard let room = Self.left(day) else { return [] }
        let from: [Meal] = meal == .dinner ? [.dinner, .lunch] : [.snack]
        var sets: [GapsOption] = [], at: [String: Int] = [:]
        // From the latest day back: the amounts are those of the last time.
        for d in sources.past.sorted(by: { $0.date > $1.date }) {
            for m in from {
                let items: [GapsItem] = d.entries.filter { $0.meal == m }.map { GapsItem($0) }
                if items.isEmpty || items.contains(where: { $0.nutrients.kcal == nil }) { continue }
                let id = items.map(\.key).sorted().joined(separator: "|")
                if let i = at[id] { sets[i].times += 1 } else {
                    at[id] = sets.count
                    sets.append(GapsOption(id: id, items: items, times: 1, last: d.date))
                }
            }
        }
        let meals = sets.compactMap { o -> GapsOption? in
            if o.kcal <= room { return o }
            // A little too big: the same meal in a smaller portion, and it says so. Half of a meal is another meal, that is not offered.
            let k = room / o.kcal
            guard k >= 0.7, o.items.allSatisfy({ ($0.grams ?? 0) > 0 }) else { return nil }
            let items = o.items.map { i in i.scaled(max(5, (i.grams! * k / 5).rounded(.down) * 5) / i.grams!) }
            let cut = GapsOption(id: o.id, items: items, times: o.times, last: o.last, cut: Int((Self.kcal(items) / o.kcal * 100).rounded()))
            return cut.kcal <= room ? cut : nil
        }
        let own = sources.recipes.compactMap { r -> GapsOption? in
            r.perServing.kcal == nil ? nil : GapsOption(id: r.id, items: [GapsItem(recipe: r)], times: 0, last: nil)
        }
        let eaten = Set(day.entries.map { $0.foodID ?? $0.recipeID ?? $0.name })
        let fresh: [GapsOption] = (meals + own).filter { o in !o.items.allSatisfy { eaten.contains($0.key) } }
        let helpful: [(option: GapsOption, gain: Double)] = fresh.map { ($0, gain($0.items)) }.filter { $0.gain > 0.2 }
        // The most helpful first; equal ones in their order.
        let ranked: [GapsOption] = helpful.enumerated()
            .sorted { a, b in a.element.gain != b.element.gain ? a.element.gain > b.element.gain : a.offset < b.offset }
            .map { $0.element.option }
        // Three different ones: two dinners that share more than half of their foods are one idea.
        var out: [GapsOption] = []
        for o in ranked {
            let keys = Set(o.items.map(\.key))
            if out.contains(where: { x in Double(x.items.filter { keys.contains($0.key) }.count) / Double(min(x.items.count, keys.count)) > 0.5 }) { continue }
            out.append(o)
            if out.count == 3 { break }
        }
        return out
    }
}

/// One option in the amounts the person has typed: what it does to the day.
struct GapsOutcome: Sendable {
    /// One line of the table: "Protein 62 → 95 g of 130".
    struct Line: Hashable, Identifiable, Sendable {
        let id: String
        let name: String
        let from: String
        let to: String
        /// "g of 130"; for vitamins nothing, the numbers are per cent.
        let tail: String?
        /// Over a target or a limit.
        let warning: String?
        /// "now at least 62 grams, then at least 95 grams".
        let spoken: String
    }

    let plan: GapsPlan
    /// Those with an amount above 0, or taken whole.
    let items: [GapsItem]

    /// `grams`: as typed, one for each item of the option; nil where the item is taken whole or the field is empty.
    init(_ plan: GapsPlan, _ option: GapsOption, grams: [Double?]) {
        self.plan = plan
        items = option.items.enumerated().compactMap { n, i in
            guard i.grams != nil else { return i }
            let g = n < grams.count ? grams[n] ?? 0 : i.grams ?? 0
            return g > 0 ? i.weighing(g) : nil
        }
    }

    private var day: DiaryDay { plan.day }
    var kcal: Double { GapsPlan.kcal(items) }
    /// Some part was named by eye: the sum is "about".
    var isEstimate: Bool { items.contains { $0.isEstimated } }
    var eaten: Double { day.totals.kcal ?? 0 }
    /// Some entries of the day do not know their calories: then both sums are "at least".
    var isEatenIncomplete: Bool { day.incomplete.contains(.kcal) }
    var goal: Double { day.goals?.kcal ?? 0 }
    var after: Double { eaten + kcal }
    var before: Int { plan.reachedNow }
    var reached: Int { plan.reach(items) }
    var counted: Int { plan.table.main.count }
    /// The share of the norm with the meal, by code; missing: unknown.
    var then: [String: Double] {
        var all: [String: Double] = [:]
        for r in plan.table.main { all[r.item.code] = GapsPlan.percent(GapsPlan.withMeal(r, items).then, r) }
        return all
    }
    /// The names of those that bring no vitamins anybody knows.
    var unknown: [String] { items.filter { $0.micros == nil }.map(\.name) }

    var lines: [Line] {
        var out: [Line] = []
        if let protein = macro(.protein, always: true) { out.append(protein) }
        out += rise
        out += [macro(.fat, always: false), macro(.carbs, always: false), sodium].compactMap { $0 }
        return out
    }

    /// The four that rise the most towards the norm.
    private var rise: [Line] {
        let found = plan.table.main.compactMap { r -> (row: NutrientRow, with: WithMeal, now: Double, to: Double)? in
            let w = GapsPlan.withMeal(r, items), now = r.percent ?? 0
            guard let to = GapsPlan.percent(w.then, r), now < 100, to - now >= 5 else { return nil }
            return (r, w, now, to)
        }
        return found.enumerated()
            .sorted { a, b in
                let x = min(100, a.element.to) - a.element.now, y = min(100, b.element.to) - b.element.now
                return x != y ? x > y : a.offset < b.offset
            }
            .prefix(4)
            .map { found in
                let x = found.element
                let from = NumberText.app.percent(x.row.percent, isLowerBound: x.row.isLowerBound)
                let to = NumberText.app.percent(x.to, isLowerBound: x.with.isLowerBound)
                let spokenFrom = x.row.percent == nil ? String(localized: "unknown") : Self.spokenPercent(x.row.percent!, x.row.isLowerBound)
                return Line(id: x.row.id, name: NutrientText.name(x.row), from: from, to: to, tail: nil, warning: nil,
                            spoken: String(localized: "now \(spokenFrom), then \(Self.spokenPercent(x.to, x.with.isLowerBound))"))
            }
    }
    private static func spokenPercent(_ value: Double, _ isLowerBound: Bool) -> String {
        let number = NumberText.app.percent(value)
        return isLowerBound ? String(localized: "at least \(number)") : number
    }

    private func macro(_ n: Nutrient, always: Bool) -> Line? {
        let target: Double? = switch n {
        case .protein: day.goals?.protein
        case .fat: day.goals?.fat
        case .carbs: day.goals?.carbs
        default: nil
        }
        guard let target, target > 0 else { return nil }
        let now = day.totals[n] ?? 0, to = now + items.reduce(0) { $0 + ($1.nutrients[n] ?? 0) }
        if !always && to <= target { return nil }
        // "Now" is at least when entries of the day do not know it; "then" also when a part of the meal does not.
        let isPartNow = day.incomplete.contains(n), isPartThen = isPartNow || items.contains { $0.nutrients[n] == nil }
        func grams(_ v: Double, _ isPart: Bool) -> MarkedNumber { NumberText.app.marked(v, isPart ? .atLeast : .exact, digits: v < 10 ? 1 : 0) }
        let from = grams(now, isPartNow), until = grams(to, isPartThen)
        return Line(id: n.rawValue, name: n.title, from: from.text, to: until.text,
                    tail: Wording.gram + " " + String(localized: "of \(NumberText.app(target))"),
                    warning: always ? nil : String(localized: "above the target"),
                    spoken: String(localized: "now \(Wording.spoken(from, Wording.spokenGrams)), then \(Wording.spoken(until, Wording.spokenGrams))")
                        + ", " + String(localized: "of \(NumberText.app(target))"))
    }

    /// Only when the meal takes the sodium of the day over its limit.
    private var sodium: Line? {
        guard let salt = plan.salt, let limit = salt.norm?.riskLimit else { return nil }
        let w = GapsPlan.withMeal(salt, items)
        guard let then = w.then, then > limit else { return nil }
        let unit = NutrientText.unit(salt.item.unit)
        let from = NumberText.app.significant(w.now, isLowerBound: salt.isLowerBound), to = NumberText.app.significant(then, isLowerBound: w.isLowerBound)
        return Line(id: salt.id, name: NutrientText.name(salt), from: from, to: to, tail: unit,
                    warning: String(localized: "above the recommended limit of \(NutrientText.amount(limit, salt.item.unit))"),
                    spoken: String(localized: "now \(w.now == nil ? String(localized: "unknown") : from + " " + unit), then \(to + " " + unit)"))
    }
}

/// The words of the page.
enum GapsText {
    /// "650 kcal left. Options from your own food"; "≤ 650" when some entries do not know their calories.
    static func link(_ day: DiaryDay) -> String { String(localized: "\(left(day)) kcal left. Options from your own food") }
    /// "Dinner, 650 kcal left", or that the target is reached.
    static func head(_ day: DiaryDay, meal: Meal) -> String {
        let rest = (GapsPlan.left(day) ?? 0) > 0 ? String(localized: "\(left(day)) kcal left") : String(localized: "the calorie target is reached")
        return meal.title + ", " + rest
    }
    private static func left(_ day: DiaryDay) -> String {
        NumberText.app.marked(GapsPlan.left(day), .remainder(isIncomplete: day.incomplete.contains(.kcal))).text
    }
    /// "13 times in the diary, last time yesterday", or "Your recipe, one portion"; and when the portion was made smaller.
    static func origin(_ o: GapsOption, today: DiaryDate) -> String {
        var text = String(localized: "Your recipe, one portion")
        if o.times > 0, let last = o.last {
            let date = last.days(since: today) == -1 ? String(localized: "yesterday") : last.inWordsShort(today: today)
            text = String(localized: "\(o.times) times in the diary") + ", " + String(localized: "last time \(date)")
        }
        if let cut = o.cut { text += ". " + String(localized: "The portion is reduced to \(NumberText.app.percent(Double(cut))) to fit into what is left") }
        return text
    }
    /// "540 kcal · norm 5 → 9 of 27"
    static func short(_ o: GapsOption, plan: GapsPlan) -> String {
        kcal(o.kcal, isEstimate: o.items.contains { $0.isEstimated }) + " · "
            + String(localized: "norm \(plan.reachedNow) → \(plan.reach(o.items)) of \(plan.table.main.count)")
    }
    /// "≈ 540 kcal" when a part was named by eye.
    static func kcal(_ value: Double, isEstimate: Bool) -> String {
        NumberText.app.marked(value, isEstimate ? .estimate : .exact).text + "\u{A0}" + Wording.kcal
    }
}
