import Foundation
import Testing
@testable import NutriKit

/// A dish (server 0.10): one entry made of parts. The rules and the cases are those of the site.
@Suite struct DishTests {
    /// The bowl of the API description, as GET /diary?nutrients=1 gives it.
    static let bowl = """
    {"id": "e1", "date": "2026-12-10", "meal": "lunch", "name": "Боул с лососем", "amount": 260, "unit": "g", "grams": 260,
     "food_id": null, "recipe_id": null, "kcal": 455, "protein_g": 30.5, "fat_g": 14.9, "sat_fat_g": null, "carbs_g": 55, "sugars_g": null,
     "fiber_g": null, "salt_g": null, "source": "mcp", "estimated": true, "logged_by": "Claude", "data_source": "dish", "parts_estimated": true,
     "micros": {"protein_g": 30.5, "vitamin_d_ug": 13.2},
     "micros_partial": {"iron_mg": {"value": 1.2, "coverage": 0.8}, "zinc_mg": {"value": 0, "coverage": 0.1}},
     "components": [
       {"food_id": "f-rice", "name": "Рис, варёный", "grams": 150, "kcal": 195, "protein_g": 4, "fat_g": 0.4, "sat_fat_g": 0.1, "carbs_g": 42,
        "sugars_g": 0, "fiber_g": 0.6, "salt_g": 0, "estimated": false, "similar": null, "micros": {"iron_mg": 0.3, "vitamin_d_ug": 0}},
       {"food_id": "f-salmon", "name": "Лосось", "grams": 80, "kcal": 200, "protein_g": 25.5, "fat_g": 14.5, "carbs_g": 0, "estimated": false,
        "similar": [{"name": "Salmon, Atlantic, raw", "g": 100}], "micros": {"iron_mg": 0.9, "vitamin_d_ug": 11}},
       {"food_id": null, "name": "Соус терияки", "grams": 30, "kcal": 60, "protein_g": 1, "fat_g": 0, "carbs_g": 13, "estimated": true,
        "similar": null, "micros": {"vitamin_d_ug": 2.2, "sodium_mg": 900}},
       "a part that is not one"
     ]}
    """
    static func dish() throws -> DiaryEntry { try JSONDecoder().decode(DiaryEntry.self, from: Data(bowl.utf8)) }

    @Test func readsADish() throws {
        let e = try Self.dish()
        #expect(e.isDish && e.components.count == 3, "a broken part is skipped, the rest stays")
        #expect(e.partsEstimated && e.isEstimated && !e.isWholeGuess, "one estimated sauce does not make the dish a guess")
        #expect(e.dataSource == .dish && e.foodID == nil)
        #expect(e.components[0].foodID == "f-rice" && e.components[0].grams == 150 && e.components[0].nutrients.kcal == 195)
        #expect(e.components[1].similar.map(\.name) == ["Salmon, Atlantic, raw"] && e.components[2].foodID == nil && e.components[2].isEstimated)
        #expect(e.components[2].nutrients.saturatedFat == nil, "unknown is not 0")
        #expect(e.components[2].micros?["sodium_mg"] == 900 && e.microsPartial?["iron_mg"] == PartialAmount(value: 1.2, coverage: 0.8))
        // What is kept on the disk reads back the same.
        #expect(try JSONDecoder().decode(DiaryEntry.self, from: JSONEncoder().encode(e)) == e)
        var all = e
        all.components = all.components.map { p in var p = p; p.isEstimated = true; return p }
        #expect(all.isWholeGuess, "every part an estimate: the dish is one")
    }

    /// An older server, a file saved before dishes, or `null`: an ordinary entry, and it is saved without the new fields.
    @Test func olderAnswersAreOrdinaryEntries() throws {
        for parts in ["", #", "components": null"#, #", "components": []"#, #", "components": "?""#] {
            let json = #"{"id": "e2", "date": "2026-12-10", "meal": "snack", "name": "Apple", "grams": 150, "kcal": 78, "estimated": true"# + parts + "}"
            let e = try JSONDecoder().decode(DiaryEntry.self, from: Data(json.utf8))
            #expect(!e.isDish && e.components.isEmpty && !e.partsEstimated && e.microsPartial == nil, "\(parts)")
            #expect(e.isWholeGuess == e.isEstimated)
            let saved = String(decoding: try JSONEncoder().encode(e), as: UTF8.self)
            #expect(!saved.contains("components") && !saved.contains("parts_estimated"))
        }
        let day = try decode(DiaryDay.self, "day")
        #expect(day.entries.allSatisfy { !$0.isDish })
    }

    /// The weight of the whole dish changes, and every part, the vitamins and what only some parts know follow it. Back at the old weight the
    /// numbers are the same again.
    @Test func thePartsFollowTheWeightAndComeBack() throws {
        let e = try Self.dish()
        let half = EntryChange(grams: 130).applied(to: e)
        #expect(half.grams == 130 && half.amount == 130 && half.nutrients.kcal == 227.5 && half.nutrients.protein == 15.25)
        #expect(half.components.map(\.grams) == [75, 40, 15])
        #expect(half.components[2].nutrients.kcal == 30 && half.components[2].micros?["sodium_mg"] == 450)
        #expect(half.micros?["vitamin_d_ug"] == 6.6 && half.microsPartial?["iron_mg"] == PartialAmount(value: 0.6, coverage: 0.8))
        #expect(EntryChange(grams: 260).applied(to: half) == e, "back at 260 g: the same numbers")

        let odd = EntryChange(grams: 300).applied(to: EntryChange(grams: 170).applied(to: e))
        let back = EntryChange(grams: 260).applied(to: odd)
        for (a, b) in zip(back.components, e.components) {
            #expect(abs(a.grams - b.grams) < 1e-9 && abs((a.nutrients.kcal ?? 0) - (b.nutrients.kcal ?? 0)) < 1e-9)
        }
        #expect(e.parts(weighing: nil) == e.components && e.parts(weighing: 260) == e.components)
        #expect(e.parts(weighing: 520).map(\.grams) == [300, 160, 60], "a weight that is being typed")
    }

    /// The calories and macros of a dish are the sum of its parts: an edit cannot set them, and none is sent.
    @Test func theNumbersOfADishAreNotSet() throws {
        let e = try Self.dish()
        let tried = EntryChange(meal: .dinner, kcal: 100, protein: .set(1), fat: .clear, carbs: .set(2))
        let after = tried.applied(to: e)
        #expect(after.nutrients == e.nutrients && after.meal == .dinner)
        let sent = tried.withoutNutrients
        #expect(!sent.setsNutrients && sent.meal == .dinner && sent.body == .object(["meal": .string("dinner")]))
        #expect(EntryChange(kcal: 5).withoutNutrients.isEmpty)
    }

    /// A dish logged again keeps its parts: foods by their id, the parts an AI estimated with their numbers for the new amount. Vitamins that a
    /// part has from similar foods are not its own, so they are not sent.
    @Test func loggedAgainItIsADishOfTheSameParts() throws {
        let e = try Self.dish()
        let again = try #require(NewEntry.dish(e, grams: 130, date: day("2026-12-11"), meal: .dinner, id: "n1"))
        #expect(NewEntry.dish(e, grams: 0, date: day("2026-12-11"), meal: .dinner) == nil)
        var plain = e
        plain.components = []
        #expect(NewEntry.dish(plain, grams: 130, date: day("2026-12-11"), meal: .dinner) == nil, "no parts: no dish")

        let shown = again.entry
        #expect(shown.isDish && shown.grams == 130 && shown.nutrients.kcal == 227.5 && shown.isEstimated && !shown.isWholeGuess)
        #expect(shown.components.map(\.grams) == [75, 40, 15] && shown.microsPartial?["iron_mg"]?.value == 0.6 && shown.dataSource == .dish)
        #expect(shown.date == day("2026-12-11") && shown.meal == .dinner && shown.foodID == nil && shown.recipeID == nil)

        guard case .object(let body) = again.body, case .array(let items)? = body["items"], case .object(let item)? = items.first,
              case .array(let parts)? = item["components"] else { Issue.record("no dish in the request"); return }
        #expect(body["date"] == .string("2026-12-11") && body["meal"] == .string("dinner"))
        #expect(item["name"] == .string("Боул с лососем") && item["grams"] == .number(130) && item["id"] == .string("n1"))
        #expect(item["kcal"] == nil && item["food_id"] == nil, "the server sums the parts")
        #expect(parts[0] == .object(["food_id": .string("f-rice"), "grams": .number(75)]))
        #expect(parts[1] == .object(["food_id": .string("f-salmon"), "grams": .number(40)]))
        guard case .object(let sauce) = parts[2] else { Issue.record("no sauce"); return }
        #expect(sauce["name"] == .string("Соус терияки") && sauce["grams"] == .number(15) && sauce["kcal"] == .number(30) && sauce["carbs_g"] == .number(6.5))
        #expect(sauce["estimated"] == .bool(true) && sauce["sat_fat_g"] == .null && sauce["micros"] == .object(["vitamin_d_ug": .number(1.1), "sodium_mg": .number(450)]))

        // Vitamins of similar foods, and the columns of the diary, do not go as the part's own.
        var borrowed = e
        borrowed.components[1].foodID = nil
        borrowed.components[2].similar = [SimilarFood(name: "Soy sauce")]
        borrowed.components[0].foodID = nil
        borrowed.components[0].micros?["protein_g"] = 4
        let sent = try #require(NewEntry.dish(borrowed, grams: 260, date: day("2026-12-11"), meal: .dinner))
        guard case .object(let b) = sent.body, case .array(let i)? = b["items"], case .object(let it)? = i.first, case .array(let ps)? = it["components"],
              case .object(let rice) = ps[0], case .object(let soy) = ps[2] else { Issue.record("no parts"); return }
        #expect(soy["micros"] == nil && rice["micros"] == .object(["iron_mg": .number(0.3), "vitamin_d_ug": .number(0)]))
        #expect(rice["grams"] == .number(150), "a tenth of a gram at most")
    }

    /// An edit before the dish is sent goes into the request for it; the queue on the disk keeps the parts.
    @Test func anUnsentDishTakesItsEdits() throws {
        let e = try Self.dish(), now = moment("2026-12-10T11:40:00.000Z")
        let new = try #require(NewEntry.dish(e, grams: 260, date: day("2026-12-10"), meal: .lunch, id: "n2"))
        var q = PendingQueue()
        q.enqueue(.addEntry(new), at: now)
        q.enqueue(.updateEntry(base: new.entry, change: EntryChange(grams: 130, meal: .dinner)), at: now)
        guard case .addEntry(let merged)? = q.operations.first?.operation else { Issue.record("the edit must go into the new entry"); return }
        #expect(q.operations.count == 1 && merged.grams == 130 && merged.meal == .dinner)
        #expect(merged.entry.components.map(\.grams) == [75, 40, 15] && merged.entry.nutrients.kcal == 227.5)
        guard case .dish(let grams, let parts) = merged.content else { Issue.record("still a dish"); return }
        #expect(grams == 130 && parts.count == 3)
        #expect(try JSONDecoder().decode(PendingQueue.self, from: JSONEncoder().encode(q)) == q, "the queue survives the disk")
        #expect(merged.replacing(foodID: "f-rice", with: "f-rice-2").entry.components[0].foodID == "f-rice-2")
        #expect(merged.foodIDs == ["f-rice", "f-salmon"])
    }

    /// "Where the numbers come from" counts each part for itself; "which food it came from" says "≥" for what only some parts know.
    @Test func vitaminsOfADish() throws {
        let e = try Self.dish()
        let kinds = NutrientOrigin.parts(of: [e])
        #expect(kinds.map(\.kind) == [.table, .similar, .guess])
        #expect(kinds.first { $0.kind == .guess }?.names == ["Соус терияки"])
        #expect(abs((kinds.first { $0.kind == .table }?.share ?? 0) - 195.0 / 455) < 1e-9)

        #expect(e.amount(of: "iron_mg") == NutrientAmount(value: 1.2, mark: .atLeast))
        #expect(e.amount(of: "zinc_mg") == nil, "at least 0 says nothing")
        #expect(e.amount(of: "vitamin_d_ug") == NutrientAmount(value: 13.2, mark: .approximate), "the sauce and the salmon bring it")
        var own = e
        own.components[1].similar = []
        own.components[2].micros?["vitamin_d_ug"] = nil
        #expect(own.amount(of: "vitamin_d_ug")?.mark == nil, "the estimated sauce has none of it")
        #expect(e.microsWithPartial?["iron_mg"] == 1.2 && e.microsWithPartial?["vitamin_d_ug"] == 13.2 && e.microsWithPartial?["zinc_mg"] == nil)
        #expect(e.partlyKnown == ["iron_mg"])

        let item = NutrientCatalogue.Item(code: "iron_mg", name: .init(en: "Iron", ru: "Железо", lt: "Geležis"), unit: .milligrams, group: .minerals)
        let apple = DiaryEntry(id: "a", date: day("2026-12-10"), meal: .snack, name: "Apple", amount: 100, unit: "g", grams: 100,
                               nutrients: Nutrients(kcal: 52), micros: ["iron_mg": 0.6])
        let row = NutrientRow(item, sum: NutrientSum(value: 1.8, coverage: 0.9, known: .entries(1, of: 2), percent: 10), norm: NutrientNorm(value: 18))
        let sources = row.sources(in: [apple, e])
        #expect(sources.map(\.id) == ["e1", "a"])
        #expect(sources[0].isLowerBound && !sources[0].isApproximate && !sources[1].isLowerBound)
    }

    /// The answer to a change has no vitamins: those of the dish stay, at its new weight, while its parts are the same.
    @Test func vitaminsStayAfterAChange() throws {
        let e = try Self.dish()
        var old = DiaryDay(date: day("2026-12-10"), today: day("2026-12-10"), entries: [e])
        old.nutrients = ["iron_mg": NutrientSum(value: 1.2, known: .entries(0, of: 1))]
        var answer = EntryChange(grams: 130).applied(to: e)
        answer.micros = nil
        answer.microsPartial = nil
        for i in answer.components.indices { answer.components[i].micros = nil }
        let kept = DiaryDay(date: day("2026-12-10"), today: day("2026-12-10"), entries: [answer]).keepingNutrients(of: old).entries[0]
        #expect(kept.micros?["vitamin_d_ug"] == 6.6 && kept.microsPartial?["iron_mg"]?.value == 0.6)
        #expect(kept.components[2].micros?["sodium_mg"] == 450 && kept.components[0].micros?["iron_mg"] == 0.15)
    }
}

extension DishTests {
    /// Apple Health gets one meal for a dish, with its sum, as for any entry; the totals of the day (and so the widgets) count it once.
    @Test func healthAndTheDayTakeTheDishWhole() throws {
        let e = try Self.dish()
        let s = HealthFoodSample(e, version: 1, timeZone: vilnius, now: moment("2026-12-10T18:00:00.000Z"))
        #expect(s.id == "e1" && s.nutrients == e.nutrients && s.values.first { $0.nutrient == .kcal }?.amount == 455)
        var d = DiaryDay(date: day("2026-12-10"), today: day("2026-12-10"), entries: [e])
        d.recalculate()
        #expect(d.totals.kcal == 455 && d.totals.protein == 30.5 && d.mealCalories[.lunch] == 455)
    }
}

@Suite struct DishStoreTests {
    /// Logged without a network, its weight changed before it is sent, and an edit of its calories that is not sent; then the server has it.
    @Test func aDishOfflineThenOnTheServer() async throws {
        let phone = Phone(), store = try phone.store()
        await phone.server.set(offline: true)
        let parts = [DishPart(foodID: quark.id, name: quark.name, grams: 100, nutrients: NutritionMath.scale(quark.per100, quantity: 100)),
                     DishPart(name: "Мёд", grams: 20, nutrients: Nutrients(kcal: 61, protein: 0, fat: 0, carbs: 16.5), isEstimated: true)]
        let eaten = DiaryEntry(id: "old", date: day("2026-12-09"), meal: .breakfast, name: "Творог с мёдом", amount: 120, unit: "g", grams: 120,
                               nutrients: Nutrients(kcal: 182, protein: 17, fat: 5, carbs: 19.2), isEstimated: true, components: parts)
        let new = try #require(NewEntry.dish(eaten, grams: 240, date: day("2026-12-10"), meal: .breakfast))
        try await store.add([new])
        var shown = await store.day().day
        #expect(shown.entries.first?.isDish == true && shown.totals.kcal == 364)
        try await store.update(try #require(shown.entries.first), EntryChange(kcal: 10))
        #expect(await store.pendingCount == 1, "nothing is sent for the calories of a dish")
        try await store.update(try #require(shown.entries.first), EntryChange(grams: 120, kcal: 10))
        shown = await store.day().day
        #expect(shown.entries.first?.nutrients.kcal == 182 && shown.entries.first?.components.map(\.grams) == [100, 20])

        await phone.server.set(offline: false)
        #expect(await store.sync() == .done)
        let saved = try #require(await phone.server.live("2026-12-10").first)
        guard case .array(let sent)? = saved["components"] else { Issue.record("the server has no parts"); return }
        #expect(sent.count == 2 && saved["grams"] == .number(120) && saved["data_source"] == .string("dish"))
        shown = await store.day().day
        #expect(shown.entries.first?.isDish == true && shown.entries.first?.components.count == 2 && shown.totals.kcal == 182)

        // Later, on the server: half of it. Then the calories, which the server would refuse: nothing is sent, and nothing fails.
        try await store.update(try #require(shown.entries.first), EntryChange(grams: 60))
        #expect(await store.sync() == .done)
        try await store.update(try #require(await store.day().day.entries.first), EntryChange(kcal: 5, protein: .set(1)))
        #expect(await store.sync() == .done)
        shown = await store.day().day
        #expect(shown.entries.first?.components.map(\.grams) == [50, 10] && shown.entries.first?.nutrients.kcal == 91)
        #expect(await store.rejected.isEmpty)
    }
}
