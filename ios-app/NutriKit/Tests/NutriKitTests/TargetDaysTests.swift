import Foundation
import Testing
@testable import NutriKit

/// "4 of 5 full days on target": what is counted and what is not.
@Suite struct TargetDaysTests {
    private let today = day("2026-12-10")

    /// The answer of the server: the calories of the days of December. `nil`: no entry of the day knows them.
    private func stats(_ days: [Int: Double?], partly: Set<Int> = [], asked: Int = 10) throws -> PeriodStats {
        func date(_ d: Int) -> String { "2026-12-" + (d < 10 ? "0" : "") + String(d) }
        let list = days.sorted { $0.key < $1.key }.map { d, kcal in
            #"{"date":"\#(date(d))","entries":3,\#(kcal.map { #""kcal":\#($0),"# } ?? "")"incomplete":[\#(partly.contains(d) || kcal == nil ? #""kcal""# : "")]}"#
        }
        let json = #"{"from":"2026-12-04","to":"\#(date(asked))","today":"\#(date(asked))","days":[\#(list.joined(separator: ","))],"goals":null}"#
        return try JSONDecoder().decode(PeriodStats.self, from: Data(json.utf8))
    }
    private func numbers(_ days: [DiaryDate]) -> [Int] { days.compactMap { Int($0.description.suffix(2)) } }

    @Test func tenPercentAboveAndBelow() throws {
        let days = TargetDays(try stats([4: 1800, 5: 2200, 6: 1799, 7: 2201, 8: 2000]), days: 7, today: today, goal: 2000)
        #expect(numbers(days.full) == [4, 5, 6, 7, 8] && numbers(days.onTarget) == [4, 5, 8] && numbers(days.empty) == [9])
        #expect(days.range == 1800...2200)
        #expect(days.enough == 800 && !days.earnsMedal)
    }
    @Test func medalForEveryFullDayOnTarget() throws {
        #expect(TargetDays(try stats([4: 1900, 5: 2100, 6: 2000, 7: 2000], partly: [6]), days: 7, today: today, goal: 2000).earnsMedal)
        #expect(!TargetDays(try stats([4: 1900, 5: 2100]), days: 7, today: today, goal: 2000).earnsMedal, "three days at least, as on the site")
        #expect(!TargetDays(try stats([4: 1900, 5: 2100, 6: 2000, 7: 2600]), days: 7, today: today, goal: 2000).earnsMedal)
        #expect(!TargetDays(try stats([:]), days: 7, today: today, goal: 2000).earnsMedal, "no full days")
        let withoutGoal = TargetDays(try stats([4: 1900]), days: 7, today: today, goal: nil)
        #expect(!withoutGoal.earnsMedal && withoutGoal.enough == 800)
        #expect(TargetDays(try stats([4: 1900]), days: 7, today: today, goal: 2300).enough == 920)
    }
    /// 10 % of 2070 or 1230 has no exact binary form: the border must not depend on it.
    @Test func theBorderCountsForEveryTarget() {
        for goal in stride(from: 1000.0, through: 5000, by: 10) {
            #expect(TargetDays.isOnTarget(goal / 10 * 9, goal: goal) && TargetDays.isOnTarget(goal / 10 * 11, goal: goal), "\(goal)")
            #expect(!TargetDays.isOnTarget(goal / 10 * 9 - 1, goal: goal) && !TargetDays.isOnTarget(goal / 10 * 11 + 1, goal: goal), "\(goal)")
            #expect(TargetDays.isEnough(goal / 10 * 4, goal: goal) && !TargetDays.isEnough(goal / 10 * 4 - 1, goal: goal), "\(goal)")
            #expect(!TargetDays.isOver(goal / 10 * 11, goal: goal) && TargetDays.isOver(goal / 10 * 11 + 1, goal: goal) && !TargetDays.isOver(goal / 2, goal: goal))
        }
    }
    /// The dial and the day ruler use the same rule: 2 400 of 2 300 is on target, not red; 2 600 is over.
    @Test func theDialAndProgressAgree() {
        #expect(TargetDays.isOnTarget(2400, goal: 2300) && !TargetDays.isOver(2400, goal: 2300))
        #expect(TargetDays.isOnTarget(2530, goal: 2300) && !TargetDays.isOver(2530, goal: 2300), "exactly 10 % over")
        #expect(!TargetDays.isOnTarget(2600, goal: 2300) && TargetDays.isOver(2600, goal: 2300))
        #expect(TargetDays.isOnTarget(2100, goal: 2300) && !TargetDays.isOver(2100, goal: 2300), "under the target is never over")
    }
    @Test func aDayUnderFortyPercentIsNotFull() throws {
        let days = TargetDays(try stats([7: 800, 8: 799, 9: 2000]), days: 7, today: today, goal: 2000)
        #expect(numbers(days.full) == [7, 9] && numbers(days.partly) == [8] && numbers(days.onTarget) == [9])
    }
    /// "At least 2000" may be 3000: it neither meets the target nor misses it.
    @Test func unknownCaloriesAreNotCounted() throws {
        let days = TargetDays(try stats([7: 2000, 8: 2000, 9: nil], partly: [8]), days: 7, today: today, goal: 2000)
        #expect(numbers(days.full) == [7] && numbers(days.onTarget) == [7] && numbers(days.partly) == [8, 9])
    }
    @Test func todayIsNotOver() throws {
        let days = TargetDays(try stats([9: 2000, 10: 2000]), days: 7, today: today, goal: 2000)
        #expect(numbers(days.full) == [9])
        #expect(![days.empty, days.partly, days.notLoaded].contains { $0.contains(today) })
        let none = TargetDays(try stats([10: 2000]), days: 7, today: today, goal: 2000)
        #expect(none.full.isEmpty && none.onTarget.isEmpty && none.empty.count == 6)
    }
    @Test func withoutATargetOnlyFullDaysAreCounted() throws {
        let some = try stats([7: 800, 8: 799, 9: 2400])
        for goal in [nil, 0.0] {
            let days = TargetDays(some, days: 7, today: today, goal: goal)
            #expect(days.goal == nil && days.range == nil && days.onTarget.isEmpty)
            #expect(numbers(days.full) == [7, 9] && numbers(days.partly) == [8])
        }
    }
    /// Without a network: the answer of 8 December. That day went on after it, and 9 December is not in it at all.
    @Test func daysAfterTheSavedAnswerAreNotLoaded() throws {
        let days = TargetDays(try stats([6: 2000, 8: 2000], asked: 8), days: 7, today: today, goal: 2000)
        #expect(numbers(days.full) == [6] && numbers(days.notLoaded) == [8, 9] && numbers(days.empty) == [4, 5, 7] && days.partly.isEmpty)
    }
    @Test func onlyDaysOfThePeriod() throws {
        let some = try stats([1: 2000, 4: 2000, 9: 2000])
        #expect(numbers(TargetDays(some, days: 7, today: today, goal: 2000).full) == [4, 9])
        let month = TargetDays(some, days: 30, today: today, goal: 2000)
        #expect(numbers(month.full) == [1, 4, 9] && month.full.count + month.empty.count == 29)
    }
}
