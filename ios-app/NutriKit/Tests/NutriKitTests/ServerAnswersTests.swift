import Foundation
import Testing
@testable import NutriKit

/// Real answers of server 0.6.0 for made-up accounts, with everything this version does not know: new databases, scores without a number, warning
/// codes, vitamins. They go through the same calls as in the app.
@Suite struct ServerAnswersTests {
    private func server(_ keys: String...) throws -> APIClient {
        let all = try decode([String: JSONValue].self, "server_0_6")
        return client(ScriptedTransport(try keys.map { key in
            let body = try JSONEncoder().encode(try #require(all[key], "\(key)"))
            return { @Sendable _ in HTTPResponse(status: 200, body: body) }
        }))
    }

    @Test func foods() async throws {
        let api = try server("search", "recent", "fridaFood")
        let found = try await api.searchFoods("хлеб")
        #expect(found.count == 7 && found[0].name == "Хлеб тостовый, пшеничный" && found[0].source.rawValue == "frida")
        #expect(found[0].per100.kcal == 254.7 && found[0].attribution?.contains("DTU") == true && !found[0].isMine)
        #expect(found.contains { $0.hasMeasures && $0.quickAmount(.ru).name == "1\u{A0}ломтик" })
        let recent = try await api.recentFoods()
        #expect(recent.count == 4 && recent.allSatisfy { ($0.lastGrams ?? 0) > 0 && $0.timesLogged == 1 })
        #expect(try await api.food(id: "x") == found[0], "the card of a food adds only what is not read")
        // What is kept on the phone reads back the same.
        #expect(try JSONDecoder().decode([Food].self, from: JSONEncoder().encode(found + recent)) == found + recent)
    }
    /// Water and salt have no number, and the app does not ask for one.
    @Test func aScoreWithoutANumber() async throws {
        let api = try server("water", "salt")
        #expect(try await api.food(id: "x").name == "Вода водопроводная")
        let salt = try await api.food(id: "x")
        #expect(salt.per100.kcal == 0 && salt.quickAmount(.ru) == PortionChoice(grams: 6, name: "1\u{A0}ч.\u{A0}ложка"))
    }
    @Test func warningCodes() async throws {
        let api = try server("saved", "goals", "suggestion")
        let saved = try await api.createFood(FoodDraft(name: "x"))
        #expect(saved.warnings.count == 4 && saved.food.isMine && saved.food.quickAmount(.lt).name == "1\u{A0}porcija")
        #expect(try await api.setGoals(Goals(kcal: 1100, protein: 90, fat: nil, carbs: nil, fiber: nil)).warnings.count == 1)
        let suggestion = try await api.calculateGoals(GoalCalculation(sex: .female, birthYear: 1960, heightCm: 150, weightKg: 48))
        #expect(suggestion.goals.kcal == 1200 && suggestion.warnings.count == 2)
    }
    /// The names are in the language of the account: the entries are stored with them.
    @Test func day() async throws {
        let api = try server("day", "dayWithNutrients")
        let day = try await api.day()
        #expect(day.entries.map(\.name) == ["Гречка, варёная", "Хлеб тостовый, пшеничный", "Яблоко с кожурой, свежее", "Сыр с рынка", "Пирог"])
        #expect(day.totals.kcal == 1335 && day.isIncomplete(.protein) && day.entries[4].isEstimated)
        var withVitamins = try await api.day()
        #expect(day.nutrients == nil && day.norms == nil && withVitamins.nutrients?.count == 93 && withVitamins.entries[0].micros?["iron_mg"] == 1.6)
        withVitamins.nutrients = nil
        withVitamins.norms = nil
        for i in withVitamins.entries.indices { withVitamins.entries[i].micros = nil }
        #expect(withVitamins == day, "vitamins change nothing else")
    }
    @Test func progressAndStats() async throws {
        let api = try server("progress", "progressOfANewcomer", "stats", "statsOfANewcomer")
        #expect(try await api.progress().weight.latest?.kg == 60.5)
        #expect(try await api.progress().totals?.entries == 0)
        #expect(try await api.stats(days: 7).days.map(\.entries) == [5])
        #expect(try await api.stats(days: 7).days.isEmpty)
    }
    @Test func recipesAndTheRest() async throws {
        let api = try server("recipes", "recipe", "config", "me", "connections", "audit")
        #expect(try await api.recipes().map(\.name) == ["Овощной суп"])
        let recipe = try await api.recipe(id: "x")
        #expect(recipe.items?.count == 3 && recipe.per100.kcal == 28.2 && recipe.per100.protein == nil)
        #expect(try await api.config().mcpURL.hasSuffix("/mcp"))
        #expect(try await api.me().user.language == .ru)
        #expect(try await api.connections().isEmpty)
        #expect(try await api.auditLog().count == 1)
    }
    /// The draft of the server's AI: the candidates come from several databases.
    @Test func aiDraft() throws {
        let json = #"""
        {"kind":"text","photo_id":null,"comment":"","items":[{"name":"Гречка варёная","grams":200,"kcal":220,"protein_g":8,"fat_g":2,"carbs_g":42,"confidence":"high",
         "selected":"a","estimated":false,"grams_estimated":true,"data_source":"frida","query":"Гречка варёная","candidates":[{"id":"a","name":"Гречка, варёная","source":"frida",
         "data_source":"frida","nutrients_known":76,"per100":{"kcal":92},"match":0.88,"remembered":false}]},
         {"name":"Бабушкин пирог","grams":120,"kcal":380,"confidence":"low","selected":null,"estimated":true,"data_source":"ai_estimate","query":"Бабушкин пирог","candidates":[]}]}
        """#
        guard case .meal(let draft) = try JSONDecoder().decode(AIAnalysis.self, from: Data(json.utf8)) else { return #expect(Bool(false)) }
        #expect(draft.items.count == 2 && draft.items[0].food?.id == "a" && draft.items[1].food == nil)
    }
}
