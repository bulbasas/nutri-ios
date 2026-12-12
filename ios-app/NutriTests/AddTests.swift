import NutriKit
import XCTest
@testable import Nutri

/// "Add": what is typed, what is looked for, what is logged together.
final class AddTests: XCTestCase {
    @MainActor
    private func open(_ state: DemoState = .usual) async throws -> (app: AppModel, store: DiaryStore) {
        let demo = Demo(state)
        await demo.start(.diary)
        return (demo.app, try XCTUnwrap(demo.app.store))
    }
    private func food(_ name: String = "Curd", kcal: Double? = 98, portions: [FoodPortion] = []) -> Food {
        Food(id: "f-" + name, name: name, source: .user, isMine: true, basis: .g, per100: Nutrients(kcal: kcal, protein: 16), portions: portions)
    }

    // MARK: Numbers

    func testAnEmptyNumberIsUnknownAndNotZero() {
        XCTAssertNil(NumberInput.amount(nil).value)
        XCTAssertNil(NumberInput.amount(nil).problem)
        var input = NumberInput(limit: 100)
        input.text = "0"
        XCTAssertEqual(input.value, 0, "a nutrient can be 0 when a person says so")
    }
    func testWhatCannotBeUsedHasAReason() {
        var input = NumberInput.amount(nil)
        for (text, problem) in [("0", NumberInput.Problem.zero), ("abc", .notANumber), ("10001", .tooLarge)] {
            input.text = text
            XCTAssertEqual(input.problem, problem, text)
            XCTAssertNil(input.value, text)
            XCTAssertNotNil(input.message, text)
            XCTAssertEqual(input.text, text, "what is typed stays")
        }
        input.text = "12,5"
        XCTAssertEqual(input.value, 12.5)
        input.text = "12.5"
        XCTAssertEqual(input.value, 12.5)
    }
    func testANumberSurvivesTheField() {
        for value in [0.5, 12.3, 100, 1234, 9999.9] { XCTAssertEqual(NumberInput.amount(value).value, value) }
    }
    func testNutrientsStayUnknown() {
        var inputs = NutrientInputs()
        XCTAssertTrue(inputs.values.isEmpty)
        inputs[.kcal].text = "120"
        inputs[.fat].text = "0"
        XCTAssertEqual(inputs.values.kcal, 120)
        XCTAssertEqual(inputs.values.fat, 0)
        XCTAssertNil(inputs.values.protein)
        XCTAssertTrue(inputs.isValid)
        inputs[.protein].text = "?"
        XCTAssertFalse(inputs.isValid)
    }

    // MARK: Own food and label

    func testTheFormAsksForTheNameAndTheCalories() {
        var form = FoodForm()
        XCTAssertFalse(form.canSave)
        form.name = "Curd snack"
        XCTAssertFalse(form.canSave, "calories are needed")
        form.nutrients[.kcal].text = "350"
        XCTAssertTrue(form.canSave)
        XCTAssertNil(form.missing)
        XCTAssertNil(form.draft.per100.protein, "an empty field is not 0")
        XCTAssertNil(form.draft.brand)
        XCTAssertTrue(form.draft.portions.isEmpty)
        form.barcode = "123"
        XCTAssertTrue(form.isBarcodeWrong)
        XCTAssertFalse(form.canSave)
    }
    func testTheLabelIsCheckedByThePerson() {
        let reading = LabelReading(per100: Nutrients(kcal: 350, fat: 0.5), basis: .g, upperBounds: [.fat], issues: [.unclear(.protein)])
        let form = FoodForm(reading.draft(barcode: "4770000000013"))
        XCTAssertNil(form.nutrients[.protein].value, "what was not read stays empty")
        XCTAssertEqual(form.barcode, "4770000000013")
        XCTAssertNotNil(reading.detail(.kcal, value: 350))
        XCTAssertNil(reading.detail(.kcal, value: 351), "changed by hand: not from the label any more")
        XCTAssertNotNil(reading.detail(.protein, value: nil))
        XCTAssertNil(reading.detail(.carbs, value: nil))
        XCTAssertNotEqual(reading.detail(.fat, value: 0.5), reading.detail(.kcal, value: 350), "a bound is said to be a bound")
        XCTAssertFalse(reading.needsAnswer)
        XCTAssertEqual(LabelReading(issues: [.noTable]).notes.count, 1)
    }
    func testValuesPerPortionNeedTheWeight() {
        let reading = LabelReading(printed: Nutrients(kcal: 120, protein: 4), issues: [.servingWeightUnknown])
        XCTAssertTrue(reading.needsAnswer)
        XCTAssertNil(FoodForm(reading.draft()).nutrients[.kcal].value, "not used before the answer")
        let answered = reading.printed(for: 30)
        XCTAssertFalse(answered.needsAnswer)
        XCTAssertEqual(answered.per100.kcal ?? 0, 400, accuracy: 0.5)
        XCTAssertFalse(answered.notes.isEmpty)
    }

    // MARK: Several foods together

    func testTheListIsLoggedWhereTheMenuSays() {
        var tray = FoodTray()
        let dinner = AddTarget(date: DiaryDate("2026-12-10")!, meal: .dinner), lunch = AddTarget(date: DiaryDate("2026-12-09")!, meal: .lunch)
        tray.add(food(), grams: 200, target: dinner)
        tray.add(food("Tea", kcal: nil), grams: 250, target: dinner)
        let entries = tray.entries(for: lunch)
        XCTAssertEqual(entries.map(\.meal), [.lunch, .lunch])
        XCTAssertEqual(Set(entries.map(\.date)), [lunch.date])
        XCTAssertEqual(entries.map(\.id), tray.items.map(\.id), "the same entries however many times the button is pressed")
        XCTAssertTrue(tray.kcal.text.contains("196"), tray.kcal.text)
        XCTAssertNotEqual(tray.kcal.text, "196", "one food does not know its calories: the sum has a sign")
        let id = tray.items[0].id
        tray.setGrams(100, of: id)
        XCTAssertEqual(tray.items[0].grams, 100)
        XCTAssertEqual(tray.items[0].id, id)
        tray.remove(id)
        XCTAssertEqual(tray.items.count, 1)
    }
    @MainActor
    func testTheDayWithAFood() async throws {
        let app = try await open().app
        let day = try XCTUnwrap(app.day?.day)
        let after = day.adding([.food(food(), grams: 100, date: day.date, meal: .dinner)])
        XCTAssertEqual(after.entries.count, day.entries.count + 1)
        XCTAssertEqual((after.totals.kcal ?? 0) - (day.totals.kcal ?? 0), 98, accuracy: 1)
    }

    // MARK: Search

    @MainActor
    func testSearch() async throws {
        let store = try await open().store
        let search = FoodSearch(pause: .zero)
        await search.refreshRecent(from: store)
        let first = try XCTUnwrap(search.recent?.first)
        XCTAssertTrue(search.isIdle)
        search.query = first.name
        await search.run(in: store)
        XCTAssertEqual(search.state, .done)
        XCTAssertTrue(search.foods.contains { $0.id == first.id })
        search.query = "zzzz nothing"
        await search.run(in: store)
        XCTAssertTrue(search.foundNothing)
        search.clear()
        XCTAssertTrue(search.foods.isEmpty)
        XCTAssertEqual(search.state, .idle)
    }
    /// Products of the shops: asked for a name when the database has few foods for it, shown under them, then found among them.
    @MainActor
    func testProductsOfTheShops() async throws {
        XCTAssertFalse(FoodSearch.namesAProduct("ke"))
        XCTAssertFalse(FoodSearch.namesAProduct("12 g"))
        XCTAssertFalse(FoodSearch.namesAProduct(DemoData.barcode), "a barcode is looked up by itself")
        XCTAssertTrue(FoodSearch.namesAProduct("Dvaro"))
        let store = try await open().store
        let search = FoodSearch(pause: .zero, shopPause: .zero)
        search.query = "Dvaro"
        await search.run(in: store)
        XCTAssertEqual(search.state, .done)
        XCTAssertTrue(search.foods.isEmpty)
        XCTAssertEqual(search.shopFoods.map(\.id), ["food-kefir"])
        XCTAssertFalse(search.isAskingShops)
        XCTAssertFalse(search.foundNothing)
        // Found once, it stays in the database: the next time it is one of its foods, and only once.
        await search.run(in: store)
        XCTAssertEqual(search.foods.map(\.id), ["food-kefir"])
        XCTAssertTrue(search.shopFoods.isEmpty)
        // The database has foods for the words but the shops have none: what was found stays as it was.
        search.query = "bread"
        await search.run(in: store)
        XCTAssertFalse(search.foods.isEmpty)
        XCTAssertTrue(search.shopFoods.isEmpty)
        search.clear()
        XCTAssertTrue(search.shopFoods.isEmpty)
    }
    /// Which portion it is, NutriKit tests (PortionTests); here are the last amount and the words.
    @MainActor
    func testTheAmountOfARow() async throws {
        let store = try await open().store
        let search = FoodSearch(pause: .zero)
        await search.refreshRecent(from: store)
        search.query = "bread"
        await search.run(in: store)
        func row(_ id: String) throws -> Food { try XCTUnwrap(search.foods.first { $0.id == "food-" + id }, id) }
        let toast = try row("toast"), rye = try row("rye")
        XCTAssertEqual(search.quick(toast), PortionChoice(grams: 28, name: "1\u{A0}slice"))
        XCTAssertEqual(FoodText.spokenAmount(search.quick(toast), of: toast), "1\u{A0}slice, " + FoodText.spokenAmount(28, of: toast))
        XCTAssertEqual(FoodText.portions(toast).map(\.name), ["1\u{A0}slice", "1\u{A0}oz"])
        XCTAssertEqual(search.quick(rye), PortionChoice(grams: 40), "the last amount")
        // The search of the server does not say the last amount.
        var found = rye
        found.lastGrams = nil
        XCTAssertEqual(search.withLastAmount(found).lastGrams, 40)
        XCTAssertEqual(search.quick(found), PortionChoice(grams: 40))
        XCTAssertNil(search.withLastAmount(toast).lastGrams)
    }
    func testPortionsOfAnOlderServer() {
        let egg = food(portions: [FoodPortion(name: "1 large", grams: 50), FoodPortion(name: "1 NLEA serving (RACC)", grams: 55)])
        XCTAssertEqual(egg.quickAmount(.app), PortionChoice(grams: 50))
        XCTAssertEqual(FoodText.portions(egg), [PortionChoice(grams: 50, name: "1 large"), PortionChoice(grams: 55, name: "portion")])
    }
    @MainActor
    func testSearchByBarcode() async throws {
        let store = try await open().store
        let search = FoodSearch(pause: .zero)
        search.query = DemoData.barcode
        await search.run(in: store)
        XCTAssertEqual(search.foods.count, 1)
        search.query = "4006381333931"
        await search.run(in: store)
        XCTAssertTrue(search.foundNothing, "nobody knows this code")
        XCTAssertNotNil(search.barcode)
    }
}
