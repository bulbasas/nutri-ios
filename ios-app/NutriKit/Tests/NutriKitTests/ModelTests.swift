import Foundation
import Testing
@testable import NutriKit

private struct Foods: Decodable { let foods: [Food]; init(from d: Decoder) throws { foods = try d.container(keyedBy: AnyKey.self).requiredList(AnyKey("foods")) } }
private struct OneRecipe: Decodable { let recipe: Recipe }

@Suite struct ModelTests {
    @Test func configIgnoresNewFields() throws {
        let c = try decode(ServerConfig.self, "config")
        #expect(c.mcpURL == "https://nutri.example/mcp" && c.apple && !c.openSignup)
        #expect(c.requiresUpdate(appVersion: "1.1.9"))
        #expect(!c.requiresUpdate(appVersion: "1.10"))
        #expect(!c.requiresUpdate(appVersion: "dev"))
    }

    @Test func me() throws {
        let m = try decode(Me.self, "me")
        #expect(m.user.language == .ru && m.user.sex == .female && m.user.goalWeightKg == 60.5 && m.user.birthYear == 1990)
        #expect(m.aiEnabled && !m.hasPassword && !m.consentRequired && m.consentReason == nil)
        #expect(m.user.createdAt == moment("2026-11-01T08:15:30.123Z"))
        // What is kept on the phone reads back the same.
        #expect(try JSONDecoder().decode(Me.self, from: JSONEncoder().encode(m)) == m)
    }

    @Test func dayFromServer() throws {
        let d = try decode(DiaryDay.self, "day")
        #expect(d.entries.count == 2 && d.totals.kcal == 552 && d.remaining?.kcal == 1348)
        #expect(d.entries[0].loggedBy == nil && d.entries[1].loggedBy == "Claude")
        #expect(d.entries[1].createdAt == moment("2026-12-10T10:55:12.345Z"))
        #expect(d.entries[1].nutrients.protein == nil, "unknown is not 0")
        #expect(d.isIncomplete(.protein) && !d.isIncomplete(.kcal) && d.hasUnknownMainNutrients)
        #expect(d.mealCalories[.dinner] == 0)
        #expect(d.burnedCalories == 180)
        #expect(try JSONDecoder().decode(DiaryDay.self, from: JSONEncoder().encode(d)) == d)
        // The phone counts the same as the server.
        var own = d
        own.recalculate()
        #expect(own == d)
    }

    @Test func tolerantFoods() throws {
        let foods = try decode(Foods.self, "foods_search").foods
        #expect(foods.map(\.id).count == 3, "a broken row is skipped, the rest stays")
        #expect(foods[1].basis == .ml && foods[1].per100.saturatedFat == nil && foods[1].attribution != nil)
        let egg = foods[2]
        #expect(egg.basis == .g && egg.source.rawValue == "a_new_source")
        #expect(egg.per100.kcal == 143, "a number sent as text")
        #expect(egg.portions == [FoodPortion(name: "1 large", grams: 50)])
        #expect(try decode(Foods.self, "recent").foods[0].quickAmount(.ru).grams == 180)
    }

    @Test func unknownMealAndSource() throws {
        let e = try JSONDecoder().decode(DiaryEntry.self, from: Data(#"{"id":7,"date":"2026-12-10","meal":"brunch","name":"x","source":"telepathy","kcal":null}"#.utf8))
        #expect(e.id == "7" && e.meal == .snack && e.source.rawValue == "telepathy" && e.nutrients.kcal == nil && e.grams == nil)
    }

    @Test func recipe() throws {
        let r = try decode(OneRecipe.self, "recipe").recipe
        #expect(r.items?.count == 2 && r.loggedBy == "ChatGPT" && r.perServing.kcal == 180 && r.per100.saturatedFat == nil)
        #expect(try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(r)) == r)
        let e = NewEntry.recipe(r, servings: 0.5, date: day("2026-12-10"), meal: .lunch)
        #expect(e.grams == 187.5 && e.nutrients.kcal == 90 && e.unit == "serving")
    }

    @Test func progress() throws {
        let p = try decode(ProgressReport.self, "progress")
        #expect(p.weight.current == 64.5)
        #expect(p.weight.goalFraction == 0.5)
        #expect(p.body == [.init(kind: "bodyfat_pct", date: day("2026-12-01"), value: 27.5)])
        #expect(try JSONDecoder().decode(ProgressReport.self, from: JSONEncoder().encode(p)) == p)
        let s = try decode(MetricSeries.self, "series_kcal")
        #expect(s.kind == .kcal && s.points[1].isIncomplete && !s.points[0].isIncomplete)
        let stats = try decode(PeriodStats.self, "stats")
        #expect(stats.average.kcal == nil && stats.average.protein == 80.5 && stats.days[0].incomplete.contains(.kcal))
    }

    @Test func serverAI() throws {
        guard case .meal(var draft) = try decode(AIAnalysis.self, "ai_meal") else { Issue.record("meal expected"); return }
        #expect(draft.items.count == 2 && draft.photoID != nil && draft.source == .aiPhoto)
        #expect(draft.items[0].problem == nil && draft.items[0].needsCheck && draft.items[0].nutrients?.kcal == 230)
        #expect(draft.items[1].food?.id == quark.id && draft.items[1].nutrients?.kcal == 182, "the chosen food counts, not the guess")
        draft.items[0].setGrams(60)
        #expect(draft.items[0].nutrients?.kcal == 115)
        let entries = draft.entries(date: day("2026-12-10"), meal: .breakfast)
        #expect(entries.count == 2 && entries[0].isEstimated && entries[1].foodID == quark.id)
        draft.items[0].isIncluded = false
        #expect(draft.entries(date: day("2026-12-10"), meal: .breakfast).count == 1)
        guard case .label(let label) = try decode(AIAnalysis.self, "ai_label") else { Issue.record("label expected"); return }
        #expect(label.food.per100.sugars == nil && label.food.portions.count == 1 && label.existing == nil)
    }

    @Test func goalsAndLists() throws {
        struct C: Decodable { let connections: [AIConnection] }
        struct A: Decodable { let actions: [AuditAction] }
        let c = try decode(C.self, "connections").connections
        #expect(c[0].canWrite && !c[1].canWrite && c[1].isPersonalKey)
        let a = try decode(A.self, "audit").actions
        #expect(a.map(\.id) == ["1042", "1041"])
        #expect(Goals(kcal: 1100).isVeryLow && Goals(kcal: 1100).canSave && !Goals(kcal: 900).canSave && !Goals(kcal: nil).canSave)
    }

    @Test func barcodes() {
        #expect(Barcode.normalized(" 4770-0000 00017") == "4770000000017" && Barcode.normalized("123") == nil)
        #expect(Barcode.hasValidCheckDigit("4006381333931") && !Barcode.hasValidCheckDigit("4006381333932"))
        #expect(Barcode.key("0012345678905") == Barcode.key("012345678905"))
    }
}

@Suite struct DateTests {
    @Test func strictDays() {
        #expect(DiaryDate("2026-02-29") == nil && DiaryDate("2028-02-29") != nil && DiaryDate("2026-2-9") == nil && DiaryDate("2026-12-10T00") == nil)
        #expect(day("2026-12-31").adding(days: 1) == day("2027-01-01"))
        #expect(day("2026-12-10").isoWeekday == 4 && day("2026-12-10").startOfWeek == day("2026-12-07"))
        #expect(day("2027-01-01").days(since: day("2026-01-01")) == 365)
    }

    @Test func midnightBelongsToTheProfile() {
        // 23:30 in Vilnius and 00:30 an hour later, while London still has the old day.
        #expect(DiaryDate(moment("2026-12-10T21:30:00.000Z"), in: vilnius) == day("2026-12-10"))
        #expect(DiaryDate(moment("2026-12-10T22:30:00.000Z"), in: vilnius) == day("2026-12-11"))
        #expect(DiaryDate(moment("2026-12-10T22:30:00.000Z"), in: TimeZone(identifier: "Europe/London")!) == day("2026-12-10"))
    }

    @Test func clockChanges() {
        // Vilnius: 29 March 2026 has 23 hours, 25 October 2026 has 25.
        func hours(_ s: String) -> Double { day(s).adding(days: 1).start(in: vilnius).timeIntervalSince(day(s).start(in: vilnius)) / 3600 }
        #expect(hours("2026-03-29") == 23 && hours("2026-10-25") == 25 && hours("2026-12-10") == 24)
        for s in ["2026-03-29", "2026-10-25"] {
            let start = day(s).start(in: vilnius)
            #expect(DiaryDate(start, in: vilnius) == day(s) && DiaryDate(start.addingTimeInterval(-1), in: vilnius) == day(s).adding(days: -1))
        }
        // Midnight that does not exist: Santiago jumps from 24:00 to 01:00 on 6 September 2026.
        let santiago = TimeZone(identifier: "America/Santiago")!
        let start = day("2026-09-06").start(in: santiago)
        #expect(DiaryDate(start, in: santiago) == day("2026-09-06") && DiaryDate(start.addingTimeInterval(-1), in: santiago) == day("2026-09-05"))
    }

    @Test func mealByHour() {
        #expect([3, 4, 10, 11, 15, 16, 21, 22].map(Meal.forHour) == [.snack, .breakfast, .breakfast, .lunch, .lunch, .dinner, .dinner, .snack])
        let clock = DiaryClock(timeZone: vilnius, now: { moment("2026-12-10T02:10:00.000Z") })
        #expect(clock.hour == 4 && clock.currentMeal == .breakfast && clock.nextMidnight == moment("2026-12-10T22:00:00.000Z"))
    }
}

@Suite struct MathTests {
    @Test func roundingAsOnTheServer() {
        #expect(NutritionMath.round(2.5) == 3 && NutritionMath.round(-2.5) == -2 && NutritionMath.round(0.49999999999999994) == 0)
        let n = NutritionMath.scale(Nutrients(kcal: 121, protein: 17, carbs: 2.75), quantity: 150)
        #expect(n.kcal == 182 && n.protein == 25.5 && n.carbs == 4.1 && n.fat == nil)
    }

    @Test func unknownIsNeverZero() {
        let s = NutritionMath.sum([Nutrients(kcal: 100, protein: 5), Nutrients(kcal: nil, protein: nil)])
        #expect(s.totals.kcal == 100 && s.totals.fat == nil && s.incomplete.contains(.kcal) && s.incomplete.contains(.fat))
        let empty = NutritionMath.sum([])
        #expect(empty.totals.kcal == 0 && empty.incomplete.isEmpty)
        #expect(NutritionMath.remaining(goals: Goals(kcal: 2000), totals: Nutrients(kcal: nil))?.kcal == nil)
        #expect(NutritionMath.remaining(goals: nil, totals: Nutrients(kcal: 5)) == nil)
    }

    @Test func labelWarnings() {
        #expect(LabelWarning.check(Nutrients(kcal: 121, protein: 17, fat: 5, carbs: 2.7, fiber: 0)).isEmpty)
        #expect(LabelWarning.check(Nutrients(kcal: 506, protein: 17, fat: 5, carbs: 2.7, fiber: 0)).contains { if case .energyMismatch = $0 { true } else { false } })
        // Bran: the missing energy is in the fiber the label does not give.
        #expect(LabelWarning.check(Nutrients(kcal: 280, protein: 15, fat: 4, carbs: 27)).isEmpty)
        #expect(LabelWarning.check(Nutrients(fat: 2, saturatedFat: 3, carbs: 5, sugars: 7)) == [.sugarsOverCarbs, .saturatedOverFat])
        #expect(LabelWarning.check(Nutrients(kcal: 1500)) == [.energyImpossible])
    }

    @Test func mealRangeAndAdvice() {
        #expect(NutritionMath.recommendedCalories(for: .lunch, goalKcal: 2000) == 600...700)
        #expect(NutritionMath.recommendedCalories(for: .snack, goalKcal: nil) == nil)
        let goals = Goals(kcal: 2000, protein: 100)
        func made(_ kcal: Double?, _ protein: Double? = 80) -> DiaryDay {
            let e = NewEntry.quick(name: "x", kcal: kcal ?? 0, protein: protein, fat: 1, carbs: 1, date: day("2026-12-10"), meal: .lunch).entry
            var d = DiaryDay(date: day("2026-12-10"), today: day("2026-12-10"), entries: [e], goals: goals)
            if kcal == nil { d.entries[0].nutrients.kcal = nil; d.recalculate() }
            return d
        }
        #expect(made(1000).advice(hour: 12) == .left(1000))
        #expect(made(1000, 30).advice(hour: 12) == .left(1000) && made(1000, 30).advice(hour: 15) == .littleProtein(eaten: 30, goal: 100))
        #expect(made(1900).advice(hour: 20) == .onTarget && made(2200).advice(hour: 20) == .overTarget(by: 200))
        #expect(made(nil).advice(hour: 12) == .unknownCalories)
        #expect(made(1000).energyShare(of: .protein) == 0.32 && made(nil).energyShare(of: .protein) == nil)
    }

    @Test func numbersAsPeopleReadThem() {
        let ru = NumberText(.ru), lt = NumberText(.lt), en = NumberText(.en)
        #expect(ru(1234.56, digits: 1) == "1\u{A0}234,6" && lt(-1234) == "−1\u{A0}234" && en(1234567.25, digits: 2) == "1,234,567.25")
        #expect(ru(nil) == "—" && ru(0) == "0" && ru(2.04, digits: 1) == "2" && en(-0.2) == "0" && ru(.nan) == "—")
        #expect(ru.total(1234, isIncomplete: true) == "≥\u{A0}1\u{A0}234" && ru.total(nil, isIncomplete: true) == "—")
    }

    @Test(arguments: [("1,5", 1.5), ("1.5", 1.5), (" 12 ", 12), ("1 234,5", 1234.5), ("1\u{A0}234", 1234), ("1,234.5", 1234.5), ("1.234,5", 1234.5),
                      (",5", 0.5), ("5,", 5), ("٣", 3)] as [(String, Double)])
    func typedNumbers(_ text: String, _ value: Double) { #expect(NumberText.parse(text) == value) }
    @Test(arguments: ["", " ", "abc", "-5", "1,2,3", "1.2.3", ",", "12 г", "1e5", "∞"])
    func notNumbers(_ text: String) { #expect(NumberText.parse(text) == nil) }
}
