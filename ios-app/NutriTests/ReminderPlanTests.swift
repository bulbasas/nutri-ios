import NutriKit
import UserNotifications
import XCTest
@testable import Nutri

final class ReminderPlanTests: XCTestCase {
    private let zone = TimeZone(identifier: "Europe/Vilnius")!
    private let day = DiaryDate("2026-12-10")! // a Thursday
    private var now: Date { day.moment(hour: 12, in: zone) }

    private func settings(_ change: (inout ReminderSettings) -> Void = { _ in }) -> ReminderSettings {
        var s = ReminderSettings()
        s.breakfast.isOn = true; s.lunch.isOn = true; s.dinner.isOn = true
        change(&s)
        return s
    }
    private func plan(_ s: ReminderSettings, _ today: ReminderToday? = nil, at moment: Date? = nil) -> [ReminderPlan.Item] {
        ReminderPlan.items(s, today: today, now: moment ?? now, timeZone: zone)
    }

    func testNothingIsOnAtFirst() {
        XCTAssertFalse(ReminderSettings().isAnyOn)
        XCTAssertEqual(plan(ReminderSettings()), [])
    }
    func testPastTimesOfTodayAreLeftOut() {
        XCTAssertEqual(plan(settings()).filter { $0.day == day }.map(\.kind), [.meal(.lunch), .meal(.dinner)])
        XCTAssertEqual(plan(settings(), at: day.moment(hour: 13, in: zone)).first?.kind, .meal(.dinner), "13:00 itself has passed")
    }
    func testLoggedMealIsSkippedOnlyToday() {
        let items = plan(settings(), ReminderToday(day: day, loggedMeals: [.lunch]))
        XCTAssertEqual(items.filter { $0.day == day }.map(\.kind), [.meal(.dinner)])
        XCTAssertEqual(items.filter { $0.day == day.adding(days: 1) }.count, 3)
    }
    func testLoggedMealStaysWhenThePersonWantsIt() {
        let items = plan(settings { $0.skipsLogged = false }, ReminderToday(day: day, loggedMeals: [.lunch]))
        XCTAssertEqual(items.filter { $0.day == day }.count, 2)
    }
    func testYesterdaysDiarySaysNothingAboutToday() {
        let items = plan(settings(), ReminderToday(day: day.adding(days: -1), loggedMeals: [.lunch, .dinner]))
        XCTAssertEqual(items.filter { $0.day == day }.count, 2)
    }
    func testWeighInOnItsDayOnly() {
        var s = ReminderSettings()
        s.weighIn.isOn = true
        s.weighInDay = 1
        XCTAssertEqual(plan(s).map(\.day), ["2026-12-14", "2026-12-21"].map { DiaryDate($0)! })
        s.weighInDay = 4
        s.weighIn.hour = 20
        XCTAssertEqual(plan(s).first?.day, day)
        XCTAssertNotEqual(plan(s, ReminderToday(day: day, hasWeight: true)).first?.day, day)
    }
    func testFitsIntoTheLimitOfIOSWithDifferentIds() {
        let items = plan(settings { $0.weighIn.isOn = true }, at: day.start(in: zone))
        XCTAssertEqual(items.count, 44)
        XCTAssertLessThanOrEqual(items.count, 64)
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
    }
    func testActionsOfNotifications() {
        typealias C = ReminderCenter
        XCTAssertEqual(C.action(category: C.mealCategory, action: "scan", meal: "lunch"), .scan(.lunch))
        XCTAssertEqual(C.action(category: C.mealCategory, action: UNNotificationDefaultActionIdentifier, meal: "dinner"), .log(.dinner))
        XCTAssertEqual(C.action(category: C.weightCategory, action: "log", meal: nil), .weigh)
        XCTAssertNil(C.action(category: C.mealCategory, action: UNNotificationDismissActionIdentifier, meal: "lunch"))
        XCTAssertNil(C.action(category: "other", action: "log", meal: nil))
    }
}
