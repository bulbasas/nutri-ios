import Foundation
import Testing
@testable import NutriKit

private func porridge(_ name: String = "Каша", oats: Double = 80) -> RecipeDraft {
    RecipeDraft(name: name, servings: 2, items: [.init(food: quark, grams: 400), .init(name: "Овсянка", grams: oats, per100: Nutrients(kcal: 370))])
}

@Suite struct RecipeStoreTests {
    /// Both servers: the one that takes the id (0.6.0) and the one that throws it away.
    @Test(arguments: [true, false]) func lostAnswerCreatesOnce(takesIDs: Bool) async throws {
        let phone = Phone(), store = try phone.store(), id = LocalID.make()
        await phone.server.set(takesRecipeIDs: takesIDs)
        let older = try await store.createRecipe(porridge(), id: LocalID.make()) // one that looks the same must not be taken for it
        #expect(try await store.refreshRecipes().count == 1)
        await phone.server.set(faults: [.lostAnswer])
        await #expect(throws: APIError.self) { try await store.createRecipe(porridge(), id: id) }
        let saved = try await store.createRecipe(porridge(), id: id)
        #expect(await phone.server.recipes.count == 2)
        #expect(saved.id != older.id && (saved.id == id) == takesIDs)
        #expect(await store.recipes()?.value.map(\.id) == [saved.id, older.id], "in the list without asking for it again")
        #expect(await store.recipe(id: saved.id)?.items?.count == 2)
    }
    /// The recipe was changed between the two tries: the server's one gets the change.
    @Test(arguments: [true, false]) func changedBeforeTheSecondTry(takesIDs: Bool) async throws {
        let phone = Phone(), store = try phone.store(), id = LocalID.make()
        await phone.server.set(takesRecipeIDs: takesIDs)
        await phone.server.set(faults: [.lostAnswer])
        await #expect(throws: APIError.self) { try await store.createRecipe(porridge(), id: id) }
        // The change reaches the server too, and that answer is lost as well: GET, (GET the list,) PUT.
        await phone.server.set(onRequest: { [server = phone.server] line in if line.hasPrefix("PUT") { await server.set(faults: [.lostAnswer]) } })
        await #expect(throws: APIError.self) { try await store.createRecipe(porridge("Каша на воде", oats: 100), id: id) }
        await phone.server.set(onRequest: nil)
        let saved = try await store.createRecipe(porridge("Каша на воде", oats: 100), id: id)
        #expect(await phone.server.recipes.count == 1)
        #expect(saved.name == "Каша на воде" && saved.yieldGrams == 500)
    }
    /// Nothing reached the server, or it said no: the next try is an ordinary one, without looking for what cannot be there.
    @Test func refusedAndOffline() async throws {
        let phone = Phone(), store = try phone.store(), id = LocalID.make()
        await phone.server.set(faults: [.offline, .status(400, "validation")])
        for code in [APIError.Code.offline, .validation] {
            do { _ = try await store.createRecipe(porridge(), id: id); Issue.record("must fail") } catch { #expect((error as? APIError)?.code == code) }
        }
        await phone.server.clearLog()
        #expect(try await store.createRecipe(porridge(), id: id).id == id)
        #expect(await phone.server.log == ["POST /recipes"])
        #expect(await store.recipes() == nil, "one recipe is not the list of all")
    }
    @Test func deletedRecipeIsGoneAtOnce() async throws {
        let phone = Phone(), store = try phone.store()
        let a = try await store.createRecipe(porridge("А"), id: LocalID.make()), b = try await store.createRecipe(porridge("Б"), id: LocalID.make())
        try await store.refreshRecipes()
        let loaded = await store.recipes()?.savedAt
        phone.clock.advance(3600)
        await phone.server.set(faults: [.offline])
        await #expect(throws: APIError.self) { try await store.deleteRecipe(id: a.id) }
        #expect(await store.recipes()?.value.count == 2, "not deleted: still there")
        // The answer is lost; the second "delete" finds nothing on the server, which is what was wanted.
        await phone.server.set(faults: [.lostAnswer])
        await #expect(throws: APIError.self) { try await store.deleteRecipe(id: a.id) }
        try await store.deleteRecipe(id: a.id)
        await phone.server.set(offline: true)
        let again = try phone.store()
        #expect(await again.recipes()?.value.map(\.id) == [b.id])
        #expect(await again.recipe(id: a.id) == nil)
        #expect(await again.recipes()?.savedAt == loaded, "the others are as old as they were")
    }
    @Test func aLateListDoesNotBringItBack() async throws {
        let phone = Phone(), store = try phone.store()
        let a = try await store.createRecipe(porridge(), id: LocalID.make())
        try await store.refreshRecipes()
        // The deletion goes through while the list is being asked for.
        await phone.server.set(onAnswer: { [server = phone.server] line in
            guard line == "GET /recipes" else { return }
            await server.set(onAnswer: nil)
            try? await store.deleteRecipe(id: a.id)
        })
        #expect(try await store.refreshRecipes().isEmpty)
        #expect(await store.recipes()?.value.isEmpty == true)
    }
}

@Suite struct ChartCacheTests {
    @Test func chartsOpenWithoutANetwork() async throws {
        let phone = Phone(), store = try phone.store()
        #expect(await store.stats(days: 7) == nil)
        #expect(await store.series(.weight) == nil)
        try await store.logWeight(80, on: day("2026-12-01"))
        #expect(await store.sync() == .done)
        let stats = try await store.refreshStats(days: 7), weights = try await store.refreshSeries(.weight, .days(90))
        let saved = phone.clock.now
        phone.clock.advance(86400)
        await phone.server.set(offline: true)
        await #expect(throws: APIError.self) { try await store.refreshStats(days: 7) }
        await #expect(throws: APIError.self) { try await store.refreshSeries(.weight, .days(90)) }

        let again = try phone.store(), keptStats = await again.stats(days: 7), keptWeights = await again.series(.weight, .days(90))
        #expect(keptStats == Cached(value: stats, savedAt: saved))
        #expect(keptStats?.value.days[0].totals.protein == 80.5 && keptStats?.value.days[0].totals.salt == nil && keptStats?.value.average.kcal == nil, "unknown stays unknown on the disk")
        #expect(keptWeights == Cached(value: weights, savedAt: saved) && keptWeights?.value.points.count == 1)
        // Every period and kind is its own.
        #expect(await again.stats(days: 30) == nil)
        #expect(await again.series(.weight) == nil)
        #expect(await again.series(.kcal, .days(90)) == nil)
        // The server counts at most 92 days: the same question, the same answer.
        await phone.server.set(offline: false)
        try await again.refreshStats(days: 500)
        #expect(await again.stats(days: 92) != nil)
    }
    /// A weight that has been sent is no longer in the queue, and the chart was loaded before it.
    @Test func sentWeightsAreInTheKeptChart() async throws {
        let phone = Phone(), store = try phone.store()
        for (d, kg) in [("2026-12-01", 80.0), ("2026-12-05", 79.0), ("2026-12-09", 78.0)] { try await store.logWeight(kg, on: day(d)) }
        #expect(await store.sync() == .done)
        try await store.refreshSeries(.weight)
        try await store.refreshSeries(.weight, .days(7))
        try await store.logWeight(79.5, on: day("2026-12-05"))
        try await store.deleteWeight(on: day("2026-12-09"))
        try await store.logWeight(81, on: day("2026-12-02"))
        #expect(await store.sync() == .done)
        await phone.server.set(offline: true)
        #expect(await store.pendingWeights.isEmpty)
        let all = await store.series(.weight)?.value.points
        #expect(all?.map(\.value) == [80, 81, 79.5] && all?.map(\.trend) == [80, nil, nil], "the line after a change is not known yet")
        #expect(await store.series(.weight, .days(7))?.value.points.map(\.date) == [day("2026-12-05")], "2 December is not in the last week")
    }
    @Test func aLateChartDoesNotLoseAWeight() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.refreshSeries(.weight)
        await phone.server.set(onAnswer: { [server = phone.server] line in
            guard line == "GET /progress/series" else { return }
            await server.set(onAnswer: nil)
            try? await store.logWeight(80, on: day("2026-12-10"))
            _ = await store.sync()
        })
        #expect(try await store.refreshSeries(.weight).points.map(\.value) == [80])
        #expect(await store.series(.weight)?.value.points.map(\.value) == [80])
    }
    @Test func nothingIsLeftAfterSignOut() async throws {
        let phone = Phone(), session = try phone.session()
        _ = try await session.restore()
        _ = try await session.refreshProfile()
        let store = try #require(await session.store)
        try await store.refreshStats(days: 7)
        await session.signOut()
        #expect(await store.stats(days: 7) == nil)
        #expect(!FileManager.default.fileExists(atPath: phone.folder.path))
    }
}
