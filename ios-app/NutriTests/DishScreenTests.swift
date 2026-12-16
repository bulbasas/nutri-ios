import NutriKit
import XCTest
@testable import Nutri

/// A dish on the screens: the lunch Claude logged by its ingredients in the demo (buckwheat, a chicken patty of one's own without vitamins, and a
/// teriyaki sauce it estimated). The rules of a dish are tested in NutriKit (DishTests).
@MainActor final class DishScreenTests: XCTestCase {
    private func open() async throws -> (AppModel, DiaryEntry) {
        let demo = Demo()
        await demo.start(.diary)
        return (demo.app, try XCTUnwrap(demo.app.day?.day.entries.first(where: \.isDish), "no dish in the demo"))
    }

    func testTheLunchOfTheDemoIsADish() async throws {
        let (app, dish) = try await open()
        XCTAssertEqual(dish.meal, .lunch)
        XCTAssertEqual(dish.components.map(\.grams), [250, 70, 30])
        XCTAssertEqual(dish.grams, 350)
        XCTAssertEqual(dish.nutrients.kcal ?? 0, dish.components.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) }, accuracy: 0.001, "the row is the sum")
        XCTAssertTrue(dish.isEstimated && !dish.isWholeGuess, "only the sauce is an estimate")
        XCTAssertEqual(dish.dataSource, .dish)

        // The words of the row and of its signature.
        XCTAssertEqual(DishText.count(3), "3 ingredients")
        XCTAssertEqual(DishText.toggle(dish), "3 ingredients: Buckwheat with a chicken patty")
        XCTAssertEqual(DishText.guess(dish), "partly an estimate")
        let lunch = try XCTUnwrap(Journal(XCTUnwrap(app.day)).meals.first { $0.meal == .lunch })
        let signed = try XCTUnwrap(lunch.rows.first { $0.signature != nil })
        XCTAssertFalse(try XCTUnwrap(signed.signature).isEstimate, "a dish with one estimated ingredient is not signed as an estimate")
        XCTAssertTrue(DishText.subtitle(dish.components[0]).hasPrefix("250"))
        XCTAssertTrue(DishText.spoken(dish.components[2]).hasSuffix("AI estimate"))
        XCTAssertFalse(DishText.spoken(dish.components[0]).contains("AI estimate"))
        XCTAssertTrue(DishText.isApproximate(dish.components[2]) && !DishText.isApproximate(dish.components[0]))

        // Where its vitamins come from: each ingredient for itself.
        XCTAssertEqual(NutrientOrigin.parts(of: [dish]).map(\.kind), [.table, .guess, .none])
        XCTAssertTrue(dish.components[0].hasMicros && !dish.components[1].hasMicros && dish.components[2].hasMicros)
        let code = try XCTUnwrap(dish.microsPartial?.filter { $0.value.value > 0 }.keys.sorted().first, "what the patty does not know")
        XCTAssertNil(dish.micros?[code])
        XCTAssertEqual(dish.amount(of: code)?.mark, .atLeast)
        let day = try XCTUnwrap(app.day?.day), item = NutrientCatalogue.Item(code: code, name: .init(en: code, ru: code, lt: code), unit: .milligrams, group: .minerals)
        let row = NutrientRow(item, sum: try XCTUnwrap(day.nutrients?[code]), norm: NutrientNorm(value: 10))
        let source = try XCTUnwrap(row.sources(in: day.entries).first { $0.id == dish.id })
        XCTAssertTrue(source.isLowerBound, "which food it came from says “at least”")
    }

    /// The vitamins of one ingredient, as a tap on it shows them: the names and norms come from the server, or the phone without a network.
    func testTheVitaminsOfAnIngredient() async throws {
        let (app, dish) = try await open()
        let names = FoodFactsModel()
        await names.loadNames(app)
        let catalogue = try XCTUnwrap(names.catalogue), norms = try XCTUnwrap(names.norms)
        let buckwheat = DishText.vitamins(dish.components[0], catalogue: catalogue, norms: norms)
        XCTAssertFalse(buckwheat.isEmpty)
        XCTAssertTrue(buckwheat.allSatisfy { $0.group == .vitamins || $0.group == .minerals })
        XCTAssertTrue(DishText.vitamins(dish.components[1], catalogue: catalogue, norms: norms).isEmpty, "the patty knows none: a sentence says so")
    }

    /// The sheet: the weight of the whole dish, the ingredients follow it; its calories are not a field.
    func testTheSheetOfADish() async throws {
        let (app, dish) = try await open()
        var draft = EntryDraft(dish)
        XCTAssertTrue(draft.hasAmount)
        XCTAssertEqual(draft.change, EntryChange())
        draft.amount.text = "175"
        XCTAssertEqual(draft.change, EntryChange(grams: 175))
        XCTAssertEqual(draft.result.components.map(\.grams), [125, 35, 15], "the ingredients follow while the weight is typed")
        XCTAssertEqual(draft.result.nutrients.kcal ?? 0, (dish.nutrients.kcal ?? 0) / 2, accuracy: 0.001)

        let changed = await app.update(dish, EntryChange(grams: 175))
        XCTAssertTrue(changed)
        let half = try XCTUnwrap(app.day?.day.entries.first { $0.id == dish.id })
        XCTAssertEqual(half.components.map(\.grams), [125, 35, 15])
        XCTAssertEqual(half.nutrients.kcal ?? 0, (dish.nutrients.kcal ?? 0) / 2, accuracy: 0.5)
        _ = await app.update(half, EntryChange(kcal: 5))
        XCTAssertEqual(app.day?.day.entries.first { $0.id == dish.id }?.nutrients.kcal, half.nutrients.kcal, "the calories of a dish are not set")
        let restored = await app.update(half, EntryChange(grams: 350))
        XCTAssertTrue(restored)
        let back = try XCTUnwrap(app.day?.day.entries.first { $0.id == dish.id })
        XCTAssertEqual(back.components.map(\.grams), [250, 70, 30])
    }

    /// "What fills the gaps" offers a dish whole and logs it again with its ingredients; what only some of them know is "at least".
    func testADishLoggedAgain() async throws {
        let (app, dish) = try await open()
        let item = GapsItem(dish)
        XCTAssertEqual(item.atLeast, dish.partlyKnown)
        XCTAssertFalse(item.atLeast.isEmpty)
        let code = try XCTUnwrap(item.atLeast.filter { (dish.microsPartial?[$0]?.value ?? 0) > 0 }.sorted().first)
        XCTAssertEqual(item.micros?[code], dish.microsPartial?[code]?.value)
        let unit = NutrientCatalogue.Item(code: code, name: .init(en: code, ru: code, lt: code), unit: .milligrams, group: .minerals)
        let row = NutrientRow(unit, sum: NutrientSum(value: 1, known: .entries(1, of: 1), percent: 10), norm: NutrientNorm(value: 10))
        XCTAssertTrue(GapsPlan.withMeal(row, [item]).isLowerBound)

        let again = item.weighing(175).entry(date: app.today, meal: .dinner)
        XCTAssertTrue(again.isDish)
        XCTAssertEqual(again.entry.components.map(\.grams), [125, 35, 15])
        let logged = await app.log([again])
        XCTAssertTrue(logged)
        let dinner = try XCTUnwrap(app.day?.day.entries(of: .dinner).first { $0.isDish })
        XCTAssertEqual(dinner.components.map(\.name), dish.components.map(\.name))
        XCTAssertEqual(dinner.components.map(\.grams), [125, 35, 15])
        XCTAssertEqual(dinner.components.map(\.isEstimated), [false, false, true])
    }
}
