// Without @testable: what README.md promises to the screens must be public.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import NutriKit
import Testing

@Suite struct PublicAPITests {
    @Test func theAppCanBeWiredTogether() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nutrikit-" + UUID().uuidString)
        let snapshots = SnapshotStore(folder: folder.appendingPathComponent("group"))
        let tokens = MemoryTokenStore()
        let session = NutriSession(
            configuration: .init(baseURL: URL(string: "https://nutri.example")!, app: AppInfo(version: "1.0.0", build: "1", system: "iOS 18.0"), language: .ru),
            transport: NoNetwork(), tokens: tokens, storage: try LocalStorage(root: folder.appendingPathComponent("diary")), snapshots: snapshots)
        #expect(try await session.restore() == .signedOut)
        for await state in await session.states() { #expect(state.me == nil); break }
        #expect(await session.beginGoogleSignIn().absoluteString.contains("challenge="))

        await tokens.setToken("ntr_st_x")
        let store = try DiaryStore(userID: "u1", api: session.api, storage: LocalStorage(root: folder), clock: DiaryClock(timeZoneID: "Europe/Vilnius"), snapshots: snapshots)
        let food = try await store.createFood(FoodDraft(name: "Сыр", per100: Nutrients(kcal: 350, protein: 25)))
        let today = await store.today, meal = await store.currentMeal
        try await store.add([.food(food, grams: 30, date: today, meal: meal), .quick(name: "Кофе", kcal: 60, date: today, meal: meal)])
        let shown = await store.day()
        #expect(shown.day.totals.kcal == 165 && shown.day.incomplete.contains(.protein) && shown.loadedAt == nil)
        try await store.update(shown.day.entries[0], EntryChange(grams: 60, note: .set("ужин")))
        try await store.delete(shown.day.entries[1])
        try await store.restore(shown.day.entries[1])
        try await store.logWeight(64.4)
        #expect(await store.sync() == .offline)
        #expect(await store.pendingCount == 4)
        #expect(await store.day().day.totals.kcal == 270)
        #expect(try await store.searchFoods("сыр").isFromPhone)

        guard case .today(let s) = DiarySnapshot.content(snapshots.load(), at: Date()) else { Issue.record("the widget has nothing to show"); return }
        #expect(NumberText(.ru).total(s.eatenKcal, isIncomplete: s.isIncomplete) == "270")
        await session.signOut()
    }
    private struct NoNetwork: HTTPTransport {
        func send(_ request: HTTPRequest) async throws -> HTTPResponse { throw URLError(.notConnectedToInternet) }
    }
}
