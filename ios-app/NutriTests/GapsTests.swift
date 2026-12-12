import NutriKit
import XCTest
@testable import Nutri

/// "What fills the gaps": when the way to it is shown, what a meal brings where a number is unknown, which meals come first, and the demo.
final class GapsTests: XCTestCase {
    private let today = DiaryDate("2026-12-12")!
    private let catalogue = NutrientCatalogue(groups: [], nutrients: [
        .init(code: "vitamin_c_mg", name: .init(en: "Vitamin C", ru: "Витамин C", lt: "Vitaminas C"), unit: .milligrams, group: .vitamins),
        .init(code: "iron_mg", name: .init(en: "Iron", ru: "Железо", lt: "Geležis"), unit: .milligrams, group: .minerals),
        .init(code: "sodium_mg", name: .init(en: "Sodium", ru: "Натрий", lt: "Natris"), unit: .milligrams, group: .minerals),
    ])
    private let norms: [String: NutrientNorm] = [
        "vitamin_c_mg": .init(value: 90), "iron_mg": .init(value: 10), "sodium_mg": .init(value: 1500, riskLimit: 2300),
    ]
    /// Today so far: vitamin C at 30 %, iron at 50 %, sodium under its limit.
    private var sums: [String: NutrientSum] {
        ["vitamin_c_mg": .init(value: 27, known: .entries(1, of: 1), percent: 30), "iron_mg": .init(value: 5, known: .entries(1, of: 1), percent: 50),
         "sodium_mg": .init(value: 1000, known: .entries(1, of: 1), percent: 67)]
    }

    private func entry(_ id: String, _ meal: Meal, kcal: Double?, grams: Double? = 100, protein: Double? = nil, micros: [String: Double]? = nil,
                       ago: Int = 0) -> DiaryEntry {
        DiaryEntry(id: id, date: today.adding(days: -ago), meal: meal, name: id, amount: grams ?? 1, unit: grams == nil ? "serving" : "g", grams: grams,
                   foodID: id, nutrients: Nutrients(kcal: kcal, protein: protein), micros: micros)
    }
    private func day(_ entries: [DiaryEntry], goal: Double? = 1800, ago: Int = 0, hasVitamins: Bool = true) -> DiaryDay {
        var d = DiaryDay(date: today.adding(days: -ago), today: today, entries: entries, goals: goal.map { Goals(kcal: $0, protein: 100) })
        if hasVitamins { d.nutrients = sums; d.norms = norms }
        return d
    }
    private func plan(_ today: DiaryDay, past: [DiaryEntry] = []) -> GapsPlan {
        let days = Dictionary(grouping: past, by: \.date).map { GapsSources.PastDay(date: $0.key, entries: $0.value) }
        return GapsPlan(GapsSources(day: today, past: days, recipes: []), catalogue: catalogue)
    }

    // MARK: When it is offered

    func testTheLinkIsOfferedAsOnTheSite() {
        func offers(_ d: DiaryDay, isOnline: Bool = true) -> Bool { GapsPlan.canOffer(d, isOnline: isOnline) }
        let lunch = day([entry("lunch", .lunch, kcal: 1000)])
        XCTAssertTrue(offers(lunch))
        XCTAssertFalse(offers(lunch, isOnline: false), "the page asks the server")
        XCTAssertFalse(offers(day([entry("lunch", .lunch, kcal: 1000, ago: 1)], ago: 1)), "only today")
        XCTAssertFalse(offers(day([entry("lunch", .lunch, kcal: 1000)], goal: nil)), "without a target nothing is left")
        XCTAssertFalse(offers(day([entry("lunch", .lunch, kcal: 1000)], goal: 0)))
        XCTAssertFalse(offers(day([entry("lunch", .lunch, kcal: 1000)], hasVitamins: false)), "the server sends no vitamins")
        XCTAssertFalse(offers(day([entry("lunch", .lunch, kcal: 719)])), "less than 40 % of the day is logged")
        XCTAssertTrue(offers(day([entry("lunch", .lunch, kcal: 720)])))
        XCTAssertTrue(offers(day([entry("lunch", .lunch, kcal: 1650)])))
        XCTAssertFalse(offers(day([entry("lunch", .lunch, kcal: 1651)])), "no room for a meal")
        // Calories nobody knows are not eaten calories: the day is not counted as logged.
        XCTAssertFalse(offers(day([entry("cake", .snack, kcal: nil), entry("tea", .snack, kcal: 50)])))
    }
    func testTheWordsOfTheLink() {
        XCTAssertEqual(GapsText.link(day([entry("lunch", .lunch, kcal: 1000)])), "800 kcal left. Options from your own food")
        let unknown = day([entry("lunch", .lunch, kcal: 1000), entry("cake", .snack, kcal: nil)])
        XCTAssertEqual(GapsText.link(unknown), "≤\u{A0}800 kcal left. Options from your own food", "the cake makes what is left a most")
        XCTAssertEqual(GapsText.head(unknown, meal: .dinner), "Dinner, ≤\u{A0}800 kcal left")
        XCTAssertEqual(GapsText.head(day([entry("lunch", .lunch, kcal: 1900)]), meal: .snack), "Snack, the calorie target is reached")
    }
    func testTheMealToFill() {
        XCTAssertEqual(GapsPlan.meal(day([entry("lunch", .lunch, kcal: 1000)])), .dinner)
        XCTAssertEqual(GapsPlan.meal(day([entry("dinner", .dinner, kcal: 1000)])), .snack, "after dinner: a snack")
    }
    func testThePageWithoutOptions() {
        XCTAssertEqual(plan(day([entry("lunch", .lunch, kcal: 1000)], goal: nil)).state, .noGoal)
        XCTAssertEqual(plan(day([entry("lunch", .lunch, kcal: 1000)], hasVitamins: false)).state, .noNutrients)
        XCTAssertEqual(plan(day([entry("lunch", .lunch, kcal: 1760)])).state, .noRoom)
        XCTAssertEqual(plan(day([entry("lunch", .lunch, kcal: 1000)])).state, .nothing, "nothing eaten before")
    }

    // MARK: Unknown is not zero

    func testWhatAMealBringsWhereANumberIsUnknown() throws {
        let p = plan(day([entry("lunch", .lunch, kcal: 1000)]))
        let c = try XCTUnwrap(p.table.rows.first { $0.item.code == "vitamin_c_mg" })
        let known = GapsItem(entry("pepper", .dinner, kcal: 30, micros: ["vitamin_c_mg": 120]))
        let silent = GapsItem(entry("bread", .dinner, kcal: 200))
        XCTAssertEqual(GapsPlan.withMeal(c, [silent]), WithMeal(now: 27, then: 27, isLowerBound: true),
                       "the bread does not say its vitamin C: the sum stays, as a least")
        XCTAssertEqual(GapsPlan.withMeal(c, [known]), WithMeal(now: 27, then: 147, isLowerBound: false))
        XCTAssertEqual(GapsPlan.withMeal(c, [known, silent]), WithMeal(now: 27, then: 147, isLowerBound: true))

        var empty = day([entry("lunch", .lunch, kcal: 1000)])
        empty.nutrients?["vitamin_c_mg"] = .init(value: nil, known: .entries(0, of: 1))
        let blank = try XCTUnwrap(plan(empty).table.rows.first { $0.item.code == "vitamin_c_mg" })
        XCTAssertEqual(GapsPlan.withMeal(blank, [silent]), WithMeal(now: nil, then: nil, isLowerBound: false), "unknown and unknown is unknown, not 0")
        XCTAssertEqual(GapsPlan.withMeal(blank, [known]), WithMeal(now: nil, then: 120, isLowerBound: true), "the day does not know: at least")
    }
    func testTheLinesOfAMeal() throws {
        let p = plan(day([entry("lunch", .lunch, kcal: 1000, protein: 30)]))
        let pepper = GapsOption(id: "pepper", items: [GapsItem(entry("pepper", .dinner, kcal: 60, grams: 150, micros: ["vitamin_c_mg": 120, "iron_mg": 3]))],
                                times: 1, last: today.adding(days: -1))
        let o = GapsOutcome(p, pepper, grams: [150])
        XCTAssertEqual(o.lines.map(\.id), ["protein_g", "vitamin_c_mg", "iron_mg"], "protein always, then the biggest rises; no sodium in the pepper")
        let protein = o.lines[0]
        XCTAssertEqual(protein.from, "30", "the day knows its protein")
        XCTAssertEqual(protein.to, "≥\u{A0}30", "the pepper does not")
        XCTAssertEqual(o.lines[1].from, "30%")
        XCTAssertEqual(o.lines[1].to, "163%")
        XCTAssertEqual(o.before, 0)
        XCTAssertEqual(o.reached, 1, "vitamin C reaches its norm, iron does not")
        XCTAssertEqual(o.counted, 2, "sodium is not counted: more of it is a risk")
        XCTAssertEqual(o.unknown, [])
        XCTAssertEqual(try XCTUnwrap(o.then["iron_mg"]), 80, accuracy: 0.001)

        // Typed grams: half of the pepper; an empty field takes the part out.
        XCTAssertEqual(GapsOutcome(p, pepper, grams: [75]).kcal, 30, accuracy: 0.001)
        XCTAssertTrue(GapsOutcome(p, pepper, grams: [nil]).items.isEmpty)
    }
    func testSodiumOverItsLimitIsSaid() {
        let p = plan(day([entry("lunch", .lunch, kcal: 1000)]))
        let soup = GapsOption(id: "soup", items: [GapsItem(entry("soup", .dinner, kcal: 300, micros: ["sodium_mg": 1500]))], times: 2, last: nil)
        let line = GapsOutcome(p, soup, grams: [100]).lines.last
        XCTAssertEqual(line?.id, "sodium_mg")
        XCTAssertNotNil(line?.warning)
    }

    // MARK: The options

    func testTheOptionsComeFromYourOwnFood() throws {
        let past = [
            entry("salmon", .dinner, kcal: 400, grams: 200, protein: 40, micros: ["vitamin_c_mg": 0, "iron_mg": 2], ago: 1),
            entry("salmon", .dinner, kcal: 400, grams: 200, protein: 40, micros: ["vitamin_c_mg": 0, "iron_mg": 2], ago: 2),
            entry("pepper", .dinner, kcal: 100, grams: 150, micros: ["vitamin_c_mg": 120, "iron_mg": 3], ago: 3),
            entry("cake", .dinner, kcal: nil, ago: 4),
            entry("steak", .dinner, kcal: 1200, grams: 300, protein: 90, ago: 5),
            entry("pasta", .dinner, kcal: 950, grams: 400, protein: 30, ago: 6),
            entry("lunch", .lunch, kcal: 300, micros: ["vitamin_c_mg": 200], ago: 7),
            entry("salmon", .dinner, kcal: 400, grams: 200, protein: 40, micros: ["vitamin_c_mg": 0, "iron_mg": 2], ago: 8),
            entry("rice", .dinner, kcal: 100, grams: 150, ago: 8),
        ]
        let p = plan(day([entry("lunch", .lunch, kcal: 1000, protein: 30)]), past: past)
        guard case .options(let options) = p.state else { return XCTFail("\(p.state)") }
        XCTAssertEqual(options.map(\.id), ["salmon", "pepper", "pasta"],
                       """
                       the most helpful first; salmon with rice is the same idea as the salmon; the cake does not know its calories; the steak would be \
                       less than 70 % of itself; today's lunch is eaten already
                       """)
        XCTAssertEqual(options[0].times, 2)
        XCTAssertEqual(options[0].last, today.adding(days: -1), "the amounts of the last time")
        XCTAssertNil(options[0].cut)
        let pasta = options[2]
        XCTAssertEqual(pasta.cut, 84)
        XCTAssertEqual(try XCTUnwrap(pasta.items.first?.grams), 335, accuracy: 0.001, "down to 5 g, to fit into the 800 kcal left")
        XCTAssertLessThanOrEqual(pasta.kcal, 800)
        XCTAssertEqual(GapsText.origin(options[0], today: today), "2 times in the diary, last time yesterday")
        XCTAssertTrue(GapsText.origin(pasta, today: today).hasSuffix(". The portion is reduced to 84% to fit into what is left"))
        XCTAssertEqual(GapsText.short(options[1], plan: p), "100\u{A0}kcal · norm 0 → 1 of 2")
    }
    func testAMealLoggedAgain() {
        let curry = GapsItem(DiaryEntry(id: "c", date: today.adding(days: -2), meal: .lunch, name: "Curry", amount: 420, unit: "g", grams: 420,
                                        nutrients: Nutrients(kcal: 640, protein: 38, salt: 2.1), isEstimated: true,
                                        micros: ["vitamin_c_mg": 21, "protein_g": 38]))
        XCTAssertEqual(curry.weighing(123.456).entry(date: today, meal: .dinner).grams, 123.5, "a tenth of a gram, as the site sends")
        let half = curry.weighing(210).entry(date: today, meal: .dinner)
        XCTAssertEqual(half.grams, 210)
        XCTAssertEqual(half.nutrients.kcal ?? 0, 320, accuracy: 0.1)
        XCTAssertTrue(half.isEstimated)
        XCTAssertEqual(half.entry.micros, ["vitamin_c_mg": 10.5], "the vitamins go with it; the columns of the diary are not vitamins")
        let salmon = GapsItem(entry("salmon", .dinner, kcal: 400, grams: 200)).entry(date: today, meal: .dinner)
        XCTAssertEqual(salmon.entry.foodID, "salmon", "a food is logged by its id: the server counts it")
    }

    // MARK: The demo

    @MainActor func testTheDemo() async throws {
        let demo = Demo()
        await demo.start(.gaps)
        let app = demo.app
        XCTAssertEqual(app.router.sheet, .gaps)
        let shown = try XCTUnwrap(app.day?.day)
        XCTAssertTrue(GapsPlan.canOffer(shown, isOnline: app.isOnline), "the link is under the vitamins of today")

        let model = GapsModel()
        await model.load(app)
        XCTAssertNil(model.failure)
        let plan = try XCTUnwrap(model.plan)
        guard case .options(let options) = model.state else { return XCTFail("\(String(describing: model.state))") }
        XCTAssertTrue((1...3).contains(options.count))
        let left = try XCTUnwrap(GapsPlan.left(plan.day))
        for o in options { XCTAssertLessThanOrEqual(o.kcal, left, o.title) }
        XCTAssertEqual(GapsPlan.meal(plan.day), .dinner)

        let first = options[0]
        let outcome = GapsOutcome(plan, first, grams: first.items.map(\.grams))
        XCTAssertGreaterThanOrEqual(outcome.reached, outcome.before)
        let logged = await app.log(outcome.items.map { $0.entry(date: plan.day.date, meal: .dinner) })
        XCTAssertTrue(logged)
        XCTAssertEqual(app.notice?.text, "Logged: Dinner")
        let dinner = app.day?.day.entries(of: .dinner).map(\.name) ?? []
        XCTAssertEqual(Set(dinner), Set(first.items.map(\.name)))
    }
    /// The page asks the server every time: when the network is gone it says so, nothing old is shown.
    @MainActor func testThePageWithoutANetwork() async throws {
        let demo = Demo(.offline)
        await demo.start()
        let model = GapsModel()
        await model.load(demo.app)
        XCTAssertNil(model.plan)
        XCTAssertNotNil(model.failure)
    }
}
