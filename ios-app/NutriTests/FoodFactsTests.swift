import NutriKit
import XCTest
@testable import Nutri

/// The card of a food: what it says where a number is unknown, and the card of the demo as the app loads it.
final class FoodFactsTests: XCTestCase {
    private func part(_ key: FoodScore.Part.Key, _ points: Double?, _ reason: String = "unknown", _ values: FoodScore.Part.Values = .init()) -> FoodScore.Part {
        FoodScore.Part(key: key, points: points, reason: reason, values: values)
    }

    // MARK: Unknown is not zero

    func testUnknownValuesOfTheScoreAreWords() {
        XCTAssertEqual(FoodFactsText.why(part(.proteinFiber, nil, "unknown", .init(protein: 3.1)), catalogue: nil),
                       "protein: 3.1\u{A0}g, fibre: unknown per 100 kcal")
        XCTAssertEqual(FoodFactsText.why(part(.salt, nil), catalogue: nil), "unknown")
        XCTAssertEqual(FoodFactsText.why(part(.micronutrients, nil, "unknown", .init(known: 3, total: 20)), catalogue: nil), "3 of 20 known")
        XCTAssertEqual(FoodFactsText.points(part(.salt, nil)), "— / 25")
        XCTAssertEqual(FoodFactsText.points(part(.salt, 17)), "17 / 25")
        let score = FoodScore(value: nil, reason: .incomplete, parts: [part(.proteinFiber, nil, "unknown", .init(missing: ["protein_g", "fiber_g"])),
                                                                     part(.micronutrients, nil), part(.sugarSatFat, 20), part(.salt, nil, "unknown", .init(missing: ["salt_g"]))])
        XCTAssertEqual(FoodFactsText.value(score), "—")
        XCTAssertEqual(FoodFactsText.missing(score), "There is no number, some data is missing: protein, fibre, vitamins and minerals, salt.")
        XCTAssertNil(FoodFactsText.noNumber(score), "the parts are there")
        XCTAssertEqual(FoodFactsText.spoken(score), "Composition score, unknown")
    }
    func testAllSugarCountsOnlyWhereSugarTookPoints() {
        let sweet = part(.sugarSatFat, 12, "sugar", .init(sugarPercent: 40, satFatPercent: 2, sugarKind: "total"))
        XCTAssertTrue(FoodFactsText.why(sweet, catalogue: nil).hasSuffix("The databases do not tell added sugar from natural, so all of it counts"))
        let lean = part(.sugarSatFat, 25, "low", .init(sugarPercent: 1, satFatPercent: 2, sugarKind: "total"))
        XCTAssertEqual(FoodFactsText.why(lean, catalogue: nil), "share of the calories: sugars 1%, saturated fat 2%")
        let fruit = part(.sugarSatFat, 25, "natural_sugar", .init(sugarPercent: 0, satFatPercent: nil, sugarKind: "natural"))
        XCTAssertEqual(FoodFactsText.why(fruit, catalogue: nil), "the sugar is natural, from fruit, vegetables or milk; saturated fat unknown of the calories")
    }
    func testScoresWithoutParts() {
        XCTAssertEqual(FoodFactsText.noNumber(FoodScore(value: nil, reason: .littleEnergy)), "Almost no calories, so there is no number.")
        XCTAssertEqual(FoodFactsText.noNumber(FoodScore(value: nil, reason: .babyFood)), "The norms are those of adults, so there is no number for baby food.")
        XCTAssertNil(FoodFactsText.noNumber(FoodScore(value: nil, reason: FoodScore.Reason(rawValue: "something_new"))), "a reason of a newer server says nothing")
        XCTAssertNil(FoodFactsText.missing(FoodScore(value: nil, reason: .littleEnergy)))
    }
    func testTheLabelMarksWhatIsNotKnown() {
        XCTAssertEqual(FoodFactsText.labelValue(.protein, nil, isEstimate: false).text, "—")
        XCTAssertEqual(FoodFactsText.labelValue(.protein, nil, isEstimate: true).text, "—", "an unknown estimate is unknown")
        XCTAssertEqual(FoodFactsText.labelValue(.protein, 12.64, isEstimate: true).text, "≈\u{A0}12.6")
        XCTAssertEqual(FoodFactsText.labelValue(.salt, 0.123, isEstimate: false).text, "0.12")
        XCTAssertEqual(FoodFactsText.labelValue(.kcal, 206.4, isEstimate: false).text, "206")
        XCTAssertEqual(FoodFactsText.label.first, .kcal)
    }
    func testTheSourceOfAFood() {
        let own = Food(id: "o", name: "Pie", per100: Nutrients(kcal: 300))
        XCTAssertEqual(FoodFactsText.source(nil, of: own), "Own food")
        let usda = Food(id: "u", name: "Egg", source: .usda, isMine: false, per100: Nutrients(kcal: 155), attribution: "USDA FoodData Central (CC0)")
        XCTAssertEqual(FoodFactsText.source(nil, of: usda), "USDA FoodData Central (CC0)", "without the card: what the list says")
        let card = FoodDetails(food: usda, source: FoodSourceInfo(name: "USDA FoodData Central, SR Legacy", changes: "Salt is calculated from sodium."),
                               dataSource: DataSource(rawValue: "usda_sr"), sourceID: "171287")
        XCTAssertEqual(FoodFactsText.source(card, of: usda), "USDA FoodData Central, SR Legacy, № 171287")
        XCTAssertEqual(FoodFactsText.changes(card), "Salt is calculated from sodium.", "in English as the server says it")
        XCTAssertNil(FoodFactsText.changes(FoodDetails(food: usda)))
    }

    // MARK: The demo

    @MainActor func testTheCardOfTheDemo() async throws {
        let demo = Demo()
        await demo.start()
        let app = demo.app, model = FoodFactsModel(), store = try XCTUnwrap(app.store)
        let recent = try await store.refreshRecentFoods()
        let salmon = try XCTUnwrap(recent.first { $0.id == "food-salmon" })
        await model.load(app, food: salmon)
        let card = try XCTUnwrap(model.details)
        XCTAssertEqual(card.food, salmon)
        let score = try XCTUnwrap(card.score)
        XCTAssertNotNil(score.value)
        XCTAssertEqual(score.parts.count, 4)
        XCTAssertEqual(card.sourceLine, "USDA FoodData Central, Foundation Foods", "the demo foods have no number in a database")
        let composition = FoodComposition(try XCTUnwrap(model.catalogue), per100: try XCTUnwrap(card.micros), grams: 150, norms: try XCTUnwrap(model.norms))
        XCTAssertEqual(composition.groups.first?.group, .vitamins)
        let d = try XCTUnwrap(composition.groups.first?.rows.first { $0.id == "vitamin_d_ug" })
        XCTAssertEqual(try XCTUnwrap(d.value), 13 * 1.5, accuracy: 0.001)
        XCTAssertFalse(composition.hasLowerBounds)

        // An own food has no card of the tables.
        let patty = try XCTUnwrap(recent.first { $0.isMine && $0.per100.kcal != nil })
        await model.load(app, food: patty)
        XCTAssertNil(model.details?.micros)
        XCTAssertNil(model.details?.source)
        XCTAssertEqual(model.details?.score?.reason, .incomplete, "an own food has no vitamins, so no number")
        await model.refuseSimilar(app, food: patty)
        XCTAssertEqual(app.notice?.text, "Saved")
    }
    /// Without a network the card is what the list knows: nothing is made up.
    @MainActor func testTheCardWithoutANetwork() async throws {
        let demo = Demo(.offline)
        await demo.start()
        let app = demo.app, model = FoodFactsModel()
        let recent = await app.store?.recentFoods()?.value ?? []
        let salmon = try XCTUnwrap(recent.first { $0.id == "food-salmon" })
        await model.load(app, food: salmon)
        XCTAssertNil(model.details)
        XCTAssertNotNil(model.catalogue, "kept on the phone")
    }
    @MainActor func testTheRecipeOfTheDemo() async throws {
        let demo = Demo()
        await demo.start()
        let app = demo.app, model = FoodFactsModel()
        let recipe = try await XCTUnwrap(app.store).refreshRecipe(id: DemoData.recipeID("bowl"))
        await model.loadNames(app)
        let c = try XCTUnwrap(FoodComposition(try XCTUnwrap(model.catalogue), recipe: recipe, norms: try XCTUnwrap(model.norms)))
        XCTAssertTrue(c.hasLowerBounds, "the cottage cheese does not say its vitamins")
        XCTAssertNil(recipe.micros, "no vitamin is known from every ingredient")
        XCTAssertEqual(recipe.score?.reason, .incomplete)
        // The phone keeps it as it came.
        let kept = await app.store?.recipe(id: DemoData.recipeID("bowl"))
        XCTAssertEqual(kept?.microsPartial, recipe.microsPartial)
        XCTAssertFalse(recipe.microsPartial?.isEmpty ?? true)
    }
}
