import Foundation
import Testing
@testable import NutriKit

/// The card of a food and of a recipe (server 0.6.0, `GET /foods/:id` and `GET /recipes/:id`): the score, the whole composition and the source, from
/// real answers; and how the composition of an amount is made of them.
@Suite struct FoodCardTests {
    private func server(_ keys: String...) throws -> (APIClient, ScriptedTransport) {
        let all = try decode([String: JSONValue].self, "server_0_6")
        let transport = ScriptedTransport(try keys.map { key in
            let body = try JSONEncoder().encode(try #require(all[key], "\(key)"))
            return { @Sendable _ in HTTPResponse(status: 200, body: body) }
        })
        return (client(transport), transport)
    }

    @Test func theCardOfAFood() async throws {
        let (api, transport) = try server("fridaFood", "fridaFood")
        let card = try await api.foodDetails(id: "x")
        let listed = try await api.food(id: "x")
        #expect(card.food == listed, "the food is the same as in the lists")
        #expect(await transport.requests.map(\.url.path) == ["/api/v1/foods/x", "/api/v1/foods/x"])
        let score = try #require(card.score)
        #expect(score.value == 66 && score.reason == nil && score.missing.isEmpty)
        #expect(score.parts.map(\.key) == [.proteinFiber, .micronutrients, .sugarSatFat, .salt])
        #expect(score.parts.map(\.points) == [16, 8, 25, 17] && score.parts.allSatisfy { $0.max == 25 })
        #expect(score.parts[0].values.protein == 3.102 && score.parts[0].values.fiber == 1.28 && score.parts[0].reason == "protein")
        #expect(score.parts[1].values.top == [.init(code: "manganese_mg", percent: 7), .init(code: "vitamin_b1_mg", percent: 5)])
        #expect(score.parts[1].values.known == 17 && score.parts[1].values.total == 20)
        #expect(score.parts[2].values.sugarPercent == 0 && score.parts[2].values.satFatPercent == 3 && score.parts[2].values.sugarKind == "added")
        #expect(score.parts[3].values.saltPer100kcal == 0.45)
        let micros = try #require(card.micros)
        #expect(micros["iron_mg"] == 0.96071 && micros["vitamin_c_mg"] == 0, "a known 0 stays 0")
        #expect(card.dataSource?.rawValue == "frida" && card.sourceID == "701" && !card.carbsWithFiber)
        let source = try #require(card.source)
        #expect(source.name == "The Danish Food Composition Database (Frida)" && source.version == "6.1, May 2026" && source.licence == "CC BY 4.0")
        #expect(source.licenceURL?.absoluteString == "https://creativecommons.org/licenses/by/4.0/" && source.url?.host == "doi.org")
        #expect(source.changes?.hasPrefix("A selection of nutrients") == true && source.attribution?.contains("Langwagen") == true)
        #expect(card.sourceLine == "The Danish Food Composition Database (Frida), № 701")
    }
    @Test func scoresWithoutAnyParts() async throws {
        let (api, _) = try server("water", "salt")
        let water = try #require(try await api.foodDetails(id: "x").score)
        #expect(water.value == nil && water.reason == .littleEnergy && water.parts.isEmpty && water.missing.isEmpty)
        let salt = try await api.foodDetails(id: "x")
        #expect(salt.score?.reason == .smallAmounts && salt.dataSource?.isUSDA == true && salt.source?.name == "USDA FoodData Central, SR Legacy")
    }
    /// An older server, or an own food: nothing is made up for what is not there.
    @Test func aCardWithoutTheNewParts() async throws {
        let old = #"{"food":{"id":"f","name":"Сыр","source":"user","mine":true,"basis":"g","per100":{"kcal":350,"protein_g":null},"portions":[]}}"#
        let api = client(ScriptedTransport([answer(200, old)]))
        let card = try await api.foodDetails(id: "f")
        #expect(card.micros == nil && card.score == nil && card.source == nil && card.dataSource == nil && card.sourceID == nil)
        #expect(card.food.isMine && card.food.per100.protein == nil && card.sourceLine == nil)
    }
    @Test func aRecipeWithoutANumber() async throws {
        let (api, _) = try server("recipe")
        let recipe = try await api.recipe(id: "x")
        let score = try #require(recipe.score)
        #expect(score.value == nil && score.reason == .incomplete && score.parts.allSatisfy { $0.points == nil })
        #expect(score.missing == ["protein_g", "fiber_g", "micronutrients", "sugars_g", "sat_fat_g", "salt_g"])
        #expect(recipe.micros == nil && recipe.similar.isEmpty)
        let water = try #require(recipe.microsPartial?["water_g"])
        #expect(water.value == 21.304 && water.coverage == 0.8693)
        // Kept on the phone and read back the same.
        #expect(try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(recipe)) == recipe)
    }
    @Test func normsAndRefusingASimilarFood() async throws {
        let norms = #"{"norms":{"iron_mg":{"value":18,"ul":45,"cdrr":null,"assumed":true},"sodium_mg":{"value":1500,"cdrr":2300},"odd":null}}"#
        let transport = ScriptedTransport([answer(200, norms), answer()])
        let api = client(transport)
        let read = try await api.norms()
        #expect(read == ["iron_mg": NutrientNorm(value: 18, upperLimit: 45, isAssumed: true), "sodium_mg": NutrientNorm(value: 1500, riskLimit: 2300)])
        try await api.refuseSimilar(foodID: "a b")
        let asked = await transport.requests
        #expect(asked.map(\.method) == ["GET", "DELETE"] && asked[1].url.absoluteString.hasSuffix("/foods/a%20b/similar"))
    }

    // MARK: The composition of an amount

    private func item(_ code: String, _ group: NutrientCatalogue.Group, combined: Bool = false) -> NutrientCatalogue.Item {
        NutrientCatalogue.Item(code: code, name: .init(en: code, ru: code, lt: code), unit: .milligrams, group: group, isCombined: combined)
    }
    private var catalogue: NutrientCatalogue {
        let groups: [NutrientCatalogue.Group] = [.general, .carbs, .fats, .protein, .vitamins, .minerals]
        return NutrientCatalogue(groups: groups.map { .init(group: $0, name: .init(en: $0.rawValue, ru: $0.rawValue, lt: $0.rawValue)) }, nutrients: [
            item("water_g", .general), item("fiber_g", .carbs), item("omega3_g", .fats), item("epa_g", .fats, combined: true),
            item("vitamin_c_mg", .vitamins), item("vitamin_d_ug", .vitamins), item("lycopene_ug", .vitamins),
            item("iron_mg", .minerals), item("sodium_mg", .minerals),
        ])
    }
    private let norms = ["vitamin_c_mg": NutrientNorm(value: 75), "vitamin_d_ug": NutrientNorm(value: 15), "iron_mg": NutrientNorm(value: 18),
                         "sodium_mg": NutrientNorm(value: 1500, riskLimit: 2300)]

    @Test func theCompositionOfAnAmount() throws {
        let per100 = ["vitamin_c_mg": 10.0, "vitamin_d_ug": 3, "lycopene_ug": 200, "iron_mg": 0, "water_g": 70, "epa_g": 0.5, "unknown_code": 4]
        let c = FoodComposition(catalogue, per100: per100, grams: 150, norms: norms)
        #expect(c.groups.map(\.group) == [.vitamins, .minerals, .general], "in the order of the site, only those that have something")
        let vitamins = try #require(c.groups.first)
        #expect(vitamins.rows.map(\.id) == ["vitamin_d_ug", "vitamin_c_mg", "lycopene_ug"], "the richest against its norm first, those without one last")
        #expect(vitamins.rows[0].value == 4.5 && vitamins.rows[0].percent == 30 && vitamins.rows[1].value == 15 && vitamins.rows[1].percent == 20)
        #expect(vitamins.rows[2].percent == nil && vitamins.rows.allSatisfy { !$0.isLowerBound })
        #expect(vitamins.highlights.map(\.id) == ["vitamin_d_ug", "vitamin_c_mg"])
        let iron = try #require(c.groups[1].rows.first)
        #expect(iron.value == 0 && iron.percent == 0 && !iron.isBlank, "a known 0 is 0")
        #expect(!c.groups.contains { $0.rows.contains { $0.id == "epa_g" || $0.id == "sodium_mg" } }, "parts of a sum and what is not known are left out")
        #expect(!c.hasLowerBounds && !c.isEmpty)
        #expect(FoodComposition(catalogue, per100: [:], grams: 100, norms: norms).isEmpty)
    }
    @Test func aPortionOfARecipe() throws {
        let plain = Recipe(id: "r", name: "Soup", servings: 2, yieldGrams: 400, per100: Nutrients(kcal: 50))
        #expect(FoodComposition(catalogue, recipe: plain, norms: norms) == nil, "a recipe of the list has no vitamins")
        var recipe = plain
        recipe.micros = ["vitamin_c_mg": 5]
        recipe.microsPartial = ["iron_mg": PartialAmount(value: 1, coverage: 0.6), "vitamin_d_ug": PartialAmount(value: 0, coverage: 0.4)]
        let c = try #require(FoodComposition(catalogue, recipe: recipe, norms: norms))
        let rows = c.groups.flatMap(\.rows)
        #expect(rows.map(\.id) == ["vitamin_c_mg", "iron_mg"], "\"at least 0\" says nothing")
        #expect(rows[0].value == 10 && !rows[0].isLowerBound, "a portion is 200 g")
        #expect(rows[1].value == 2 && rows[1].isLowerBound && rows[1].knownShare == 60)
        #expect(c.hasLowerBounds)
    }
    @Test func theCompositionInWords() throws {
        let bread = Food(id: "b", name: "Bread", per100: Nutrients(kcal: 250, protein: 8, saturatedFat: 0.8, sugars: 3.3, fiber: 3.3, salt: 1.1))
        let lines = FoodLevel.lines(bread, micros: ["iron_mg": 3, "vitamin_c_mg": 1, "sodium_mg": 900], norms: norms, catalogue: catalogue)
        #expect(lines.map(\.kind) == [.protein, .fiber, .vitamins, .sugars, .saturatedFat, .salt])
        #expect(lines.map(\.level) == [.medium, .low, nil, .low, .low, .medium])
        #expect(lines[2].richest.map(\.code) == ["iron_mg"], "15% of the norm and more; sodium is a limit, not a richness")
        let water = Food(id: "w", name: "Juice", basis: .ml, per100: Nutrients(kcal: 3, sugars: nil, salt: 0.8))
        let few = FoodLevel.lines(water, micros: nil, norms: nil, catalogue: nil)
        #expect(few.map(\.kind) == [.sugars, .saturatedFat, .salt], "under 5 kcal protein and fibre say nothing")
        #expect(few.map(\.level) == [nil, nil, .high], "unknown is not low; a drink has half the limits")
    }
}
