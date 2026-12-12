import Foundation
import Testing
@testable import NutriKit

/// "What fills the gaps" (GET /gaps, core.ts getGaps): what the page is counted from, read from a real day and a real recipe; and a meal of the
/// past logged again, as the site sends it.
@Suite struct GapsSourcesTests {
    @Test func theSourcesOfThePage() async throws {
        let all = try decode([String: JSONValue].self, "server_0_8")
        let today = try #require(all["day"])
        guard case .object(let d) = today, case .array(let entries)? = d["entries"], let first = entries.first,
              case .object(let r)? = all["recipe"], let recipe = r["recipe"] else { throw CancellationError() }
        let answer: JSONValue = .object([
            "day": today,
            "past": .array([.object(["date": .string("2026-12-10"), "entries": .array([first, .string("not an entry")])]), .string("not a day")]),
            "recipes": .array([recipe, .object(["id": .number(1)])]),
        ])
        let body = try JSONEncoder().encode(answer)
        let transport = ScriptedTransport([{ @Sendable _ in HTTPResponse(status: 200, body: body) }])
        let sources = try await client(transport).gaps()
        #expect(await transport.requests.map(\.url.path) == ["/api/v1/gaps"])
        #expect(sources.day.date == day("2026-12-11") && sources.day.nutrients != nil && sources.day.norms != nil)
        #expect(sources.past.map(\.date) == [day("2026-12-10")], "a broken day is left out, not the answer")
        let entry = try #require(sources.past.first?.entries.first)
        #expect(sources.past.first?.entries.count == 1)
        #expect(entry.micros?["vitamin_c_mg"] == 0.4, "the vitamins of the entry come with it")
        #expect(sources.recipes.count == 1)
    }

    @Test func aMealOfThePastLoggedAgain() throws {
        func item(_ e: NewEntry) throws -> [String: JSONValue] {
            guard case .object(let o) = e.body, case .array(let a)? = o["items"], case .object(let i)? = a.first else { throw CancellationError() }
            return i
        }
        let date = day("2026-12-12")
        let food = NewEntry.again(name: "Лосось", foodID: "f1", recipeID: nil, grams: 150, nutrients: Nutrients(kcal: 309, protein: 33),
                                  micros: ["vitamin_d_ug": 16.5], isEstimated: false, date: date, meal: .dinner, id: "e1")
        #expect(try item(food) == ["id": .string("e1"), "food_id": .string("f1"), "grams": .number(150)], "the server counts a food itself")
        #expect(food.entry.nutrients.kcal == 309 && food.entry.foodID == "f1")

        let recipe = NewEntry.again(name: "Боул", foodID: nil, recipeID: "r1", grams: 320, nutrients: Nutrients(kcal: 480), micros: nil,
                                    isEstimated: false, date: date, meal: .dinner, id: "e2")
        #expect(try item(recipe) == ["id": .string("e2"), "recipe_id": .string("r1"), "grams": .number(320)])

        // A free entry keeps all it knows; the columns of the diary do not go in as vitamins.
        let curry = NewEntry.again(name: " Карри ", foodID: nil, recipeID: nil, grams: 300,
                                   nutrients: Nutrients(kcal: 540, protein: 30, saturatedFat: 4, salt: 1.2),
                                   micros: ["vitamin_c_mg": 12, "protein_g": 30], isEstimated: true, date: date, meal: .dinner, id: "e3")
        #expect(try item(curry) == [
            "id": .string("e3"), "name": .string("Карри"), "grams": .number(300), "kcal": .number(540), "protein_g": .number(30), "fat_g": .null,
            "carbs_g": .null, "fiber_g": .null, "sat_fat_g": .number(4), "salt_g": .number(1.2), "micros": .object(["vitamin_c_mg": .number(12)]),
            "estimated": .bool(true),
        ])
        #expect(curry.entry.micros == ["vitamin_c_mg": 12])
        let smaller = try #require(curry.absorbing(EntryChange(grams: 150)))
        #expect(try item(smaller)["micros"] == .object(["vitamin_c_mg": .number(6)]), "a smaller portion, fewer vitamins")

        // Without a weight it is taken whole.
        let cake = NewEntry.again(name: "Торт", foodID: nil, recipeID: nil, grams: nil, nutrients: Nutrients(kcal: 320), micros: ["protein_g": 5],
                                  isEstimated: false, date: date, meal: .snack, id: "e4")
        let whole = try item(cake)
        #expect(whole["grams"] == nil && whole["micros"] == nil && whole["kcal"] == .number(320))
        #expect(cake.entry.unit == "serving" && cake.entry.amount == 1)
    }
}
