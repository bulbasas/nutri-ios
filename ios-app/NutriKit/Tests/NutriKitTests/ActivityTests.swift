import Foundation
import Testing
@testable import NutriKit

/// "Count activity" (server 0.9.2): the day's target has what was burned in it, the saved target stays apart.
@Suite struct ActivityTests {
    private func day(_ json: String) throws -> DiaryDay { try JSONDecoder().decode(DiaryDay.self, from: Data(json.utf8)) }
    private let counted = #"""
    {"date":"2026-12-13","today":"2026-12-13","entries":[],"totals":{"kcal":null},"incomplete":[],"meals_kcal":{},
     "goals":{"kcal":2320,"protein_g":120,"fat_g":70,"carbs_g":250,"fiber_g":null,"valid_from":"2026-12-13","activity":"half"},
     "remaining":{"kcal":2320},"exercises":[],"burned_kcal":0,
     "activity":{"counted":"half","burned_kcal":640,"source":"apple_health","added_kcal":320,"target_kcal":2000}}
    """#

    @Test func theDayKeepsTheSavedTargetApart() throws {
        let d = try day(counted)
        #expect(d.goals?.kcal == 2320)
        #expect(d.goals?.activity == .half)
        #expect(d.activity == DayActivity(counted: .half, burnedKcal: 640, source: .appleHealth, targetKcal: 2000))
        #expect(d.savedGoals?.kcal == 2000)
        #expect(d.savedGoals?.protein == 120)
        #expect(try JSONDecoder().decode(DiaryDay.self, from: JSONEncoder().encode(d)) == d)
        // An older server: no activity, and the targets are the saved ones.
        let old = try day(#"{"date":"2026-12-13","today":"2026-12-13","entries":[],"totals":{},"incomplete":[],"goals":{"kcal":2000}}"#)
        #expect(old.activity == nil)
        #expect(old.goals?.activity == .off)
        #expect(old.savedGoals?.kcal == 2000)
    }

    @Test func newBurnedCaloriesMoveTheTargetOfTheDay() throws {
        var d = try day(counted)
        d.takeBurned(901.4, from: .appleHealth)
        #expect(d.activity?.burnedKcal == 901)
        #expect(d.activity?.addedKcal == 451)
        #expect(d.goals?.kcal == 2451)
        #expect(d.remaining?.kcal == 2451)
        #expect(d.savedGoals?.kcal == 2000)
    }

    @Test func newSavedTargetsKeepWhatWasBurned() throws {
        var d = try day(counted)
        d.setGoals(Goals(kcal: 1800, activity: .full))
        #expect(d.goals?.kcal == 2440)
        #expect(d.activity?.addedKcal == 640)
        d.setGoals(Goals(kcal: 2400, activity: .off))
        #expect(d.activity == nil)
        #expect(d.goals?.kcal == 2400)
        // Nothing to take while the target does not count it.
        d.takeBurned(500, from: .appleHealth)
        #expect(d.goals?.kcal == 2400)
    }

    @Test func aDayMadeOnThePhoneCountsWorkoutsLoggedByHand() {
        let d = DiaryDay(date: DiaryDate("2026-12-13")!, today: DiaryDate("2026-12-13")!, goals: Goals(kcal: 2000, activity: .half),
                         exercises: [Exercise(id: "1", title: "Run", kcal: 300), Exercise(id: "2", title: "Walk", kcal: nil)])
        #expect(d.activity?.source == .exercises)
        #expect(d.activity?.addedKcal == 150)
        #expect(d.goals?.kcal == 2150)
    }

    @Test func switchingAnswersSayHowTheTargetMoved() throws {
        let a = try JSONDecoder().decode(ActivityModeAnswer.self, from: Data(#"{"activity":"full","goals":{"kcal":2000,"activity":"full"},"target_change":{"from":2610,"to":2000}}"#.utf8))
        #expect(a.goals?.activity == .full)
        #expect(a.targetChange?.from == 2610)
        #expect(a.targetChange?.to == 2000)
        let same = try JSONDecoder().decode(ActivityModeAnswer.self, from: Data(#"{"activity":"half","goals":{"kcal":2000,"activity":"half"},"target_change":null}"#.utf8))
        #expect(same.targetChange == nil)
    }
}
