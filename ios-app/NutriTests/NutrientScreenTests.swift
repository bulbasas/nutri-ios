import NutriKit
import XCTest
@testable import Nutri

/// The pictures and the words of vitamins. What counts as reached, known and furthest is tested in NutriKit (NutrientTests).
final class NutrientScreenTests: XCTestCase {
    private func item(_ code: String, _ group: NutrientCatalogue.Group = .vitamins, _ unit: NutrientCatalogue.Unit = .milligrams) -> NutrientCatalogue.Item {
        NutrientCatalogue.Item(code: code, name: .init(en: "Vitamin " + code, ru: "Витамин " + code, lt: "Vitaminas " + code), unit: unit, group: group)
    }
    /// - Parameter percent: of a norm of 10; nil: nobody knows it.
    private func row(_ code: String, _ percent: Double?, isComplete: Bool = true, coverage: Double = 1, norm: NutrientNorm? = NutrientNorm(value: 10),
                     _ group: NutrientCatalogue.Group = .vitamins) -> NutrientRow {
        NutrientRow(item(code, group), sum: NutrientSum(value: percent.map { $0 / 10 }, coverage: coverage, known: .entries(isComplete ? 2 : 1, of: 2), percent: percent), norm: norm)
    }

    // MARK: With the data of the demo

    @MainActor func testTheDayOfTheDemoShowsEverySign() async throws {
        let demo = Demo()
        await demo.start(.nutrients)
        XCTAssertEqual(demo.app.router.sheet, .nutrients(.day))
        let day = try XCTUnwrap(demo.app.day?.day), model = NutrientListModel()
        XCTAssertFalse(model.isReady(.day))
        await model.load(demo.app, .day)
        XCTAssertTrue(model.isReady(.day))
        XCTAssertNil(model.failure)
        let table = try XCTUnwrap(NutrientTable(XCTUnwrap(model.catalogue), day: day))
        XCTAssertEqual(table.main.count, 27)
        XCTAssertTrue((1..<27).contains(table.reachedCount))
        XCTAssertEqual(table.others.map(\.group), [.carbs, .fats, .protein, .general])
        XCTAssertFalse(table.unknown.isEmpty, "a dash")
        XCTAssertEqual(table.furthest.count, 3)
        let lowest = try XCTUnwrap(NutrientText.lowest(table))
        XCTAssertFalse(lowest.contains("≥"), "the line says the sign in words: \(lowest)")
        XCTAssertTrue(table.rows.contains { $0.excess != nil }, "over a limit")
        XCTAssertTrue(table.rows.contains { $0.estimated != nil } && table.rows.contains { $0.knownShare != nil })
        XCTAssertEqual(NutrientOrigin.parts(of: day.entries).map(\.kind), NutrientOrigin.Kind.allCases.filter { $0 != .similar }, "what a person without the matching sees")
        let b12 = try XCTUnwrap(table.rows.first { $0.id == "vitamin_b12_ug" })
        XCTAssertFalse(b12.sources(in: day.entries).isEmpty)
        for n in [Nutrient.protein, .saturatedFat, .sugars, .fiber] {
            XCTAssertEqual(try XCTUnwrap(day.nutrients?[n.rawValue]?.value), try XCTUnwrap(day.totals[n]), accuracy: 0.1, "\(n): the same in the details of the day")
        }
    }
    @MainActor func testTheAverageOfTheDemo() async throws {
        let demo = Demo(), model = NutrientListModel()
        await demo.start()
        await model.load(demo.app, .days(7))
        let stats = try XCTUnwrap(model.stats[7])
        let table = try XCTUnwrap(NutrientTable(XCTUnwrap(model.catalogue), stats: stats))
        XCTAssertEqual(table.main.count, 27)
        XCTAssertGreaterThan(table.reachedCount, 0)
        XCTAssertTrue(table.main.allSatisfy { $0.sources(in: []).isEmpty }, "an average has no entries to open")
    }
    /// The answer to a change has no vitamins: they stay on the screen until the day is read again.
    @MainActor func testVitaminsStayAfterAChange() async throws {
        let demo = Demo()
        await demo.start()
        let app = demo.app, before = try XCTUnwrap(app.day?.day), egg = try XCTUnwrap(before.entries.first { $0.foodID == "food-egg" })
        let b12 = try XCTUnwrap(before.nutrients?["vitamin_b12_ug"]?.value)
        await app.update(egg, EntryChange(grams: 220))
        XCTAssertNotNil(app.day?.day.nutrients)
        for _ in 0..<300 where app.day?.day.nutrients?["vitamin_b12_ug"]?.value == b12 { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertGreaterThan(try XCTUnwrap(app.day?.day.nutrients?["vitamin_b12_ug"]?.value), b12)
    }
    /// Without a network the last numbers are shown and the reason is said; with nothing saved only the reason.
    @MainActor func testTheListWithoutANetwork() async {
        let demo = Demo(.offline), model = NutrientListModel()
        await demo.start()
        await model.load(demo.app, .days(7))
        XCTAssertNotNil(model.stats[7])
        XCTAssertNotNil(model.failure)
        await model.load(demo.app, .days(30))
        XCTAssertNil(model.stats[30])
        XCTAssertNotNil(model.failure)
        XCTAssertTrue(model.isReady(.days(30)))
    }

    // MARK: The comb

    func testColumnsFillTheWidth() throws {
        let comb = CombLayout([[row("a", 50), row("b", 100), row("c", nil)], [row("d", 250), row("e", 0)]], width: 300)
        XCTAssertEqual(comb.columns.count, 5)
        // Three gaps of 2 inside the groups and one of 12 between them.
        for column in comb.columns { XCTAssertEqual(column.width, (300 - 3 * 2 - 12) / 5, accuracy: 0.001) }
        XCTAssertEqual(comb.columns.first?.x, 0)
        let last = try XCTUnwrap(comb.columns.last)
        XCTAssertEqual(last.x + last.width, 300, accuracy: 0.001)
        XCTAssertEqual(comb.columns[3].x - comb.columns[2].x - last.width, 12, accuracy: 0.001)
        // Each group has its own piece of the line.
        XCTAssertEqual(comb.groups.count, 2)
        XCTAssertEqual(comb.groups[0].upperBound, comb.columns[2].x + last.width, accuracy: 0.001)
        XCTAssertEqual(comb.groups[1].lowerBound, comb.columns[3].x, accuracy: 0.001)
    }
    func testTheNormStandsAtFourFifths() throws {
        let comb = CombLayout([[row("a", 50), row("b", 100), row("c", nil), row("d", 250)]], width: 100)
        XCTAssertEqual(CombLayout.norm, 0.8, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(comb.columns[0].fill), 0.4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(comb.columns[1].fill), CombLayout.norm, accuracy: 0.001)
        XCTAssertNil(comb.columns[2].fill, "unknown is not an empty column")
        XCTAssertEqual(comb.columns[3].fill, 1, "above 125% nothing more is drawn")
        XCTAssertEqual(comb.columns.map(\.isReached), [false, true, false, true])
    }
    func testNothingToDraw() {
        XCTAssertTrue(CombLayout([], width: 300).columns.isEmpty)
        XCTAssertTrue(CombLayout([[], []], width: 300).groups.isEmpty)
        XCTAssertTrue(CombLayout([[row("a", 50), row("b", 50)]], width: 1).columns.isEmpty, "a view without a width yet")
        let one = CombLayout([[], [row("a", 50, isComplete: false)]], width: 40)
        XCTAssertEqual(one.columns.first?.width, 40)
        XCTAssertEqual(one.columns.first?.hasUnknown, true)
    }

    // MARK: The bars

    func testBarOfANorm() throws {
        XCTAssertNil(NormBarLayout(row("a", 50, norm: nil)), "nothing to measure against")
        XCTAssertNil(NormBarLayout(row("a", 50, norm: NutrientNorm(value: nil, upperLimit: 5))))
        XCTAssertEqual(try XCTUnwrap(NormBarLayout(row("a", 100))?.fill), NormBarLayout.norm, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(NormBarLayout(row("a", 900))?.fill), 1, accuracy: 0.001)
        let unknown = try XCTUnwrap(NormBarLayout(row("a", nil)))
        XCTAssertNil(unknown.fill)
        XCTAssertFalse(unknown.isReached)
        // "At least 0" tells nothing: drawn as unknown.
        XCTAssertNil(try XCTUnwrap(NormBarLayout(row("a", 0, isComplete: false))).fill)
    }
    func testOriginsFillTheBar() {
        let widths = OriginLayout.widths([0.5, 0.3, 0.2], in: 106)
        XCTAssertEqual(widths.reduce(0, +), 100, accuracy: 0.001)
        XCTAssertEqual(widths[0], 50, accuracy: 0.001)
        let small = OriginLayout.widths([0.999, 0.001], in: 103)
        XCTAssertEqual(small[1], 6, accuracy: 0.001, "a part that is there is seen")
        XCTAssertEqual(small.reduce(0, +), 100, accuracy: 0.001)
        XCTAssertEqual(OriginLayout.widths([], in: 100), [])
        XCTAssertEqual(OriginLayout.widths([1, 1], in: 0), [0, 0])
        XCTAssertEqual(OriginLayout.widths([1, 1], in: 7), [2, 2], "too narrow for both: equal parts")
    }

    // MARK: The words

    func testNumberOfARow() {
        XCTAssertTrue(NutrientText.number(row("a", 17)).hasPrefix("17"))
        XCTAssertTrue(NutrientText.number(row("a", 17, isComplete: false)).hasPrefix("≥"))
        XCTAssertEqual(NutrientText.number(row("a", nil)), NumberText.unknown)
        // Without a norm: the amount.
        let free = NutrientRow(item("k2", .vitamins, .micrograms), sum: NutrientSum(value: 23.4, known: .entries(1, of: 1)), norm: nil)
        XCTAssertEqual(NutrientText.number(free), "23\u{A0}" + NutrientText.unit(.micrograms))
        XCTAssertEqual(NutrientText.details(free), "")
    }
    func testDetailsSayWhatIsNotCertain() {
        XCTAssertFalse(NutrientText.details(row("a", 50)).contains("·"), "known in full: only the amount")
        let partly = row("a", 50, isComplete: false, coverage: 0.6)
        XCTAssertEqual(NutrientText.details(partly).components(separatedBy: " · ").count, 2)
        XCTAssertTrue(NutrientText.details(partly).hasPrefix("≥"))
        XCTAssertFalse(NutrientText.spoken(partly).contains("≥"), "VoiceOver says it in words")
        XCTAssertFalse(NutrientText.details(row("a", nil)).isEmpty)
        XCTAssertNotEqual(NutrientText.details(row("a", nil)), NutrientText.details(row("a", 0, isComplete: false)), "no data is not the same as none in what is known")
    }
    func testExcess() {
        XCTAssertNil(NutrientText.excess(row("a", 100)))
        XCTAssertNotNil(NutrientText.excess(row("a", 100, norm: NutrientNorm(value: 10, upperLimit: 5))))
        let sodium = NutrientText.excess(row("a", 100, norm: NutrientNorm(value: 10, riskLimit: 5), .minerals))
        XCTAssertNotNil(sodium)
        XCTAssertNotEqual(sodium, NutrientText.excess(row("a", 100, norm: NutrientNorm(value: 10, upperLimit: 5))))
    }
    func testSimilarFoodsAreNamedOnce() throws {
        XCTAssertNil(NutrientText.similar([]))
        let note = try XCTUnwrap(NutrientText.similar([SimilarFood(name: "Rice"), SimilarFood(name: "Salmon"), SimilarFood(name: "Rice")]))
        XCTAssertTrue(note.contains("Rice, Salmon"), note)
        XCTAssertFalse(note.contains("Salmon, Rice"), note)
    }
    func testFoodsOfAnOrigin() {
        XCTAssertNil(NutrientText.foods(NutrientOrigin(kind: .table, share: 1, names: ["Egg"])))
        XCTAssertEqual(NutrientText.foods(NutrientOrigin(kind: .guess, share: 1, names: ["A", "B"])), "A, B")
        XCTAssertEqual(NutrientText.foods(NutrientOrigin(kind: .none, share: 1, names: ["A", "B", "C", "D"])), "A, B, C…")
    }
}
