import Foundation
import Testing
@testable import NutriKit

/// Health on paper: remembers what the app would have written.
actor PaperHealth: HealthWriter {
    struct Refused: Error {}
    var meals: [String: HealthFoodSample] = [:]
    var weighings: [String: HealthWeightSample] = [:]
    var calls: [String] = []
    var refusesSaving = false
    func set(refusesSaving: Bool) { self.refusesSaving = refusesSaving }
    func clear() { calls = [] }

    func save(_ new: [HealthFoodSample]) throws {
        if refusesSaving { throw Refused() }
        calls.append("save \(new.count)")
        // As HealthKit: a copy that is not newer is ignored.
        for m in new where m.version > (meals[m.id]?.version ?? 0) { meals[m.id] = m }
    }
    func deleteMeals(_ ids: [String]) { calls.append("delete \(ids.count)"); for id in ids { meals[id] = nil } }
    func save(_ weighing: HealthWeightSample) { weighings[weighing.id] = weighing }
    func deleteWeighings(_ ids: [String]) { for id in ids { weighings[id] = nil } }
    func deleteEverything(knowsOfMeals: Bool) throws {
        calls.append(knowsOfMeals ? "delete all, meals too" : "delete all")
        if refusesSaving { throw Refused() }
        meals = [:]
        weighings = [:]
    }
}

@Suite struct HealthTests {
    let now = moment("2026-12-10T11:40:00.000Z") // 13:40 in Vilnius
    func entry(_ id: String = "a", _ date: String = "2026-12-10", meal: Meal = .lunch, name: String = "Суп", created: String? = nil,
               of n: Nutrients = Nutrients(kcal: 180, protein: 8, fat: 0, salt: 2.5)) -> DiaryEntry {
        DiaryEntry(id: id, date: day(date), meal: meal, name: name, amount: 300, unit: "g", grams: 300, nutrients: n, createdAt: created.map(moment))
    }
    func diary(_ entries: [DiaryEntry], _ date: String = "2026-12-10") -> DiaryDay {
        DiaryDay(date: day(date), today: day("2026-12-10"), localTime: "13:40", timeZoneID: "Europe/Vilnius", entries: entries)
    }
    func plan(_ days: [DiaryDay], _ ledger: HealthLedger = HealthLedger()) -> HealthPlan { HealthPlan(days: days, ledger: ledger, timeZone: vilnius, now: now) }

    @Test func onlyWhatIsKnownIsWritten() {
        let s = HealthFoodSample(entry(), version: 3, timeZone: vilnius, now: now)
        #expect(s.values.map(\.nutrient) == [.kcal, .protein, .fat, .salt], "carbs, sugars, fiber and saturated fat are unknown")
        #expect(s.values.first { $0.nutrient == .fat }?.amount == 0, "a known zero is a value")
        #expect(s.values.first { $0.nutrient == .salt }?.amount == 1, "2.5 g of salt is 1 g of sodium")
        #expect(s.values[0].unit == .kilocalorie && s.values[1].unit == .gram)
        #expect(s.syncIdentifier == "nutri.entry.a" && s.values[1].syncIdentifier == "nutri.entry.a.protein_g")
        #expect(Set(s.values.map(\.syncIdentifier) + [s.syncIdentifier]).count == 5)
        #expect(HealthFoodSample(entry(of: Nutrients(protein: 8)), version: 1, timeZone: vilnius, now: now).values.isEmpty, "no calories, no meal")
    }

    @Test func momentIsAGuessThatFitsTheMeal() {
        func at(_ e: DiaryEntry, _ zone: TimeZone = vilnius) -> Date { HealthFoodSample.moment(of: e, in: zone, now: now) }
        #expect(at(entry(created: "2026-12-10T11:05:00.000Z")) == moment("2026-12-10T11:05:00.000Z"), "written down at lunch time")
        #expect(at(entry(meal: .breakfast, created: "2026-12-10T11:05:00.000Z")) == moment("2026-12-10T06:00:00.000Z"), "breakfast noted at lunch")
        #expect(at(entry("a", "2026-12-09", meal: .dinner, created: "2026-12-10T11:05:00.000Z")) == moment("2026-12-09T17:00:00.000Z"), "yesterday, noted today")
        #expect(at(entry(meal: .dinner)) == now, "a dinner planned for today is not in the future")
        // The clock went back on 25 October: the meal keeps its hour on the wall.
        #expect(at(entry("a", "2026-10-24", meal: .breakfast)) == moment("2026-10-24T05:00:00.000Z"))
        #expect(at(entry("a", "2026-10-25", meal: .breakfast)) == moment("2026-10-25T06:00:00.000Z"))
    }

    @Test func planIsTheDifference() async throws {
        let health = PaperHealth()
        var ledger = HealthLedger()
        let first = plan([diary([entry("a"), entry("b", meal: .dinner), entry("c", of: Nutrients(protein: 5))])])
        #expect(first.save.map(\.id) == ["a", "b"] && first.delete.isEmpty, "the one without calories waits")
        try await first.carryOut(with: health, updating: &ledger)
        #expect(plan([diary([entry("a"), entry("b", meal: .dinner)])], ledger).isEmpty)
        let later = HealthPlan(days: [diary([entry("a"), entry("b", meal: .dinner)])], ledger: ledger, timeZone: vilnius, now: now.addingTimeInterval(6 * 3600))
        #expect(later.isEmpty, "the guessed hour of the dinner does not move as time passes")

        // Changed, deleted, calories gone, moved to a day that is not loaded.
        let next = plan([diary([entry("a", of: Nutrients(kcal: 200))])], ledger)
        #expect(next.save.map(\.id) == ["a"] && next.delete == ["b"])
        #expect(next.save[0].version > first.save[0].version, "Health ignores a copy that is not newer")
        #expect(next.save[0].moment == first.save[0].moment)
        try await next.carryOut(with: health, updating: &ledger)
        #expect(ledger.entryIDs == ["a"])
        #expect(plan([diary([entry("a", of: Nutrients(protein: 5))])], ledger).delete == ["a"])
        #expect(plan([], ledger).isEmpty, "a day that is not loaded says nothing")
        #expect(plan([diary([], "2026-12-09")], ledger).isEmpty)
        let moved = plan([diary([]), diary([entry("a", "2026-12-09", of: Nutrients(kcal: 200))], "2026-12-09")], ledger)
        #expect(moved.save.map(\.id) == ["a"] && moved.delete.isEmpty, "moved, not deleted")
        #expect(plan([diary([entry("z", "2026-12-11")], "2026-12-11")]).isEmpty, "tomorrow's plan is not eaten yet")
    }

    @Test func beforeTheSwitchOnlyWhatWasWrittenIsKeptInLine() async throws {
        let old = diary([entry("a", "2026-12-08"), entry("b", "2026-12-08")], "2026-12-08")
        func later(_ days: [DiaryDay], _ ledger: HealthLedger) -> HealthPlan { HealthPlan(days: days, ledger: ledger, since: day("2026-12-10"), timeZone: vilnius, now: now) }
        #expect(later([old], HealthLedger()).isEmpty, "old days are not added")
        var ledger = HealthLedger()
        try await plan([diary([entry("a", "2026-12-08")], "2026-12-08")]).carryOut(with: PaperHealth(), updating: &ledger)
        let corrected = later([diary([entry("a", "2026-12-08", of: Nutrients(kcal: 90)), entry("b", "2026-12-08")], "2026-12-08")], ledger)
        #expect(corrected.save.map(\.id) == ["a"] && corrected.delete.isEmpty)
        #expect(later([diary([entry("b", "2026-12-08")], "2026-12-08")], ledger).delete == ["a"])
    }

    @Test func aNewInstallationReplacesOldCopies() {
        let before = plan([diary([entry()])])
        let after = HealthPlan(days: [diary([entry(of: Nutrients(kcal: 90))])], ledger: HealthLedger(), timeZone: vilnius, now: now.addingTimeInterval(60))
        #expect(after.save[0].version > before.save[0].version, "the ledger is gone with the app, the samples in Health are not")
    }

    @Test func storeKeepsHealthInLine() async throws {
        let phone = Phone(), health = PaperHealth()
        let start = day("2026-12-09")
        let first = try phone.store()
        try await first.updateHealth(with: health, since: start)
        #expect(await health.calls == [], "nothing is loaded")
        _ = try await first.refreshDay()
        let e = phone.quarkEntry()
        try await first.add([e, phone.quarkEntry(100, meal: .lunch)])
        await health.set(refusesSaving: true)
        await #expect(throws: PaperHealth.Refused.self) { try await first.updateHealth(with: health, since: start) }
        await health.set(refusesSaving: false)
        // Two at once, and again after a restart: everything is written once.
        async let one: Void = first.updateHealth(with: health, since: start)
        async let two: Void = first.updateHealth(with: health, since: start)
        _ = try await (one, two)
        #expect(await health.calls == ["save 2"])
        let store = try phone.store()
        _ = await store.sync()
        try await store.updateHealth(with: health, since: start)
        #expect(await health.calls == ["save 2"], "the server's answer changes nothing")
        try await store.delete(try #require(await store.day().day.entries.first { $0.id == e.id }))
        try await store.updateHealth(with: health, since: start)
        #expect(await health.meals.count == 1)

        // Switched off and on again later: new entries of the old days are not added, corrections of the written ones go through.
        let tomorrow = day("2026-12-11")
        try await store.add([phone.quarkEntry(50, meal: .snack)])
        try await store.updateHealth(with: health, since: tomorrow)
        #expect(await health.meals.count == 1)
        let written = try #require(await store.day().day.entries.first { $0.meal == .lunch })
        try await store.update(written, EntryChange(grams: 300))
        try await store.updateHealth(with: health, since: tomorrow)
        #expect(await health.meals[written.id]?.nutrients.kcal == 363)
        try await store.delete(written)
        try await store.updateHealth(with: health, since: tomorrow)
        #expect(await health.meals.isEmpty)
    }

    @Test func removalTakesEverythingAndForgetsIt() async throws {
        let phone = Phone(), health = PaperHealth(), start = day("2026-12-09")
        let s = try phone.session()
        try await s.restore()
        let store = try #require(await s.store)
        _ = try await store.refreshDay()
        try await store.add([phone.quarkEntry()])
        try await store.updateHealth(with: health, since: start)
        await health.save(HealthWeightSample(kg: 64, on: start, timeZone: vilnius, now: now))
        await health.clear()
        await health.set(refusesSaving: true)
        await #expect(throws: PaperHealth.Refused.self) { try await s.removeFromHealth(with: health) }
        await health.set(refusesSaving: false)
        try await s.removeFromHealth(with: health)
        #expect(await health.calls == ["delete all, meals too", "delete all, meals too"], "after an error the list is still there")
        #expect(await health.meals.isEmpty)
        #expect(await health.weighings.isEmpty)
        // The list on the phone may be gone with an earlier installation: Health is asked all the same.
        await health.clear()
        try await s.removeFromHealth(with: health)
        #expect(await health.calls == ["delete all"])
        try await store.updateHealth(with: health, since: start)
        #expect(await health.meals.count == 1, "nothing counts as written any more")

        // The consent is taken back: the diary is closed, the list of what was written is still there.
        try await s.revokeHealthConsent()
        #expect(await s.store == nil)
        await health.clear()
        try await s.removeFromHealth(with: health)
        #expect(await health.calls == ["delete all, meals too"])
        try await s.removeFromHealth(with: health)
        #expect(await health.calls.last == "delete all")
    }

    @Test func weightIsOnePerDay() {
        let today = HealthWeightSample(kg: 64.4, on: day("2026-12-10"), timeZone: vilnius, now: now)
        #expect(today.id == "2026-12-10" && today.moment == now && today.syncIdentifier == "nutri.weight.2026-12-10")
        let earlier = HealthWeightSample(kg: 64.4, on: day("2026-12-01"), timeZone: vilnius, now: now)
        #expect(earlier.moment == moment("2026-12-01T06:00:00.000Z"))
        #expect(HealthWeightSample(kg: 64, on: day("2026-12-10"), timeZone: vilnius, now: now.addingTimeInterval(5)).version > today.version)
    }
}
